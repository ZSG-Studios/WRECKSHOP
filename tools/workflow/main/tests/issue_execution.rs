mod support;

use serde_json::{Value, json};
use std::{fs, process::Stdio, time::{SystemTime, UNIX_EPOCH}};
use support::{CLA, COD, Fixture, ID};

const OVERVIEW: &str = "markdowns/issues/WS-651/README.md";
const REPAIR: &str = "markdowns/issues/WS-651/repair.md";
const REVIEW: &str = "markdowns/issues/WS-651/review.md";
const VERIFY: &str = "markdowns/issues/WS-651/verification.md";
// A synthetic workflow selector, never a product/build-target credit.
const SELECTOR: &str = "workflow-fixture/check-issues";

fn fixture() -> Fixture {
    let f = Fixture::new();
    f.put("Cargo.toml", "[workspace]\n");
    f.put(OVERVIEW, "# WS-651 — Isolated execution fixture\n\n[Issue register](../../issues.md)\n\n\
        **Stage** Stage 1\n**State** Repairing\n**Owner** Testing\n**Next** Check the fixture\n\n\
        ## Finding\n2027-01-01: Fixture author records an isolated workflow validation subject.\n\n\
        ## Repair and review\n2027-01-01: Fixture author changes the checked-out document; no product is modified.\n\
        [Repair](repair.md) and [Review](review.md)\n\n\
        ## Verification\n2027-01-01: Fixture verifier must run the installed check-issues child and preserve its streams.\n\
        [Verification](verification.md)\n\n\
        ## History\n2027-01-01: Fixture author creates this synthetic issue before checkout.\n");
    for (file, heading) in [(REPAIR,"Repair"),(REVIEW,"Review"),(VERIFY,"Verification")] {
        f.put(file,&format!("# {heading}\n\n[Overview](README.md)\n\n\
            ## 2027-01-01 — Fixture author\n\n\
            Isolated {heading} record for WS-651. Inputs are this fixture's canonical documents.\n\
            No production result or issue closure is claimed.\n"));
    }
    let index=f.out(COD,&["generate-issue-index"]);
    assert!(index.status.success(),"{index:?}");
    assert!(index.stderr.is_empty());
    f.put("markdowns/issues.md",&String::from_utf8(index.stdout).unwrap());
    f
}

fn utc() -> String {
    let seconds=SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_secs();
    let leap=|year:u64|u64::from(year%4==0&&(year%100!=0||year%400==0));
    let mut days=seconds/86400;
    let mut year=1970;
    while days>=365+leap(year){days-=365+leap(year);year+=1;}
    let mut month=1;
    for length in [31,28+leap(year),31,30,31,30,31,31,31,30,31,30,31] {
        if days<length {break;} days-=length;month+=1;
    }
    format!("{year:04}-{month:02}-{:02}T{:02}:{:02}:{:02}Z",days+1,
        seconds/3600%24,seconds/60%60,seconds%60)
}

// This fixture envelope is derived from a real completed CLI invocation. It
// exercises receipt admission only; it does not represent a production run.
fn execute(f:&Fixture, run:&str, stale_index:bool) -> (String,Value) {
    let fix=f.ok(COD,&["issues",ID])["claim"]["fix"].clone();
    let sources:Vec<_>=fix["files"].as_object().unwrap().iter().map(|(file,sha)|
        json!({"path":file,"sha256":sha})).collect();
    let dir=format!(".data/validation/verification/{run}");
    let started=utc();
    let mut result=json!({"schema":1,"run":run,"result":"incomplete",
        "host":"windows","target":"windows","host_arch":"x86_64","target_arch":"x86_64",
        "diagnostic":false,"offline":true,"route":"test-case","startedUtc":started,
        "selections":[{"run":run,"result":"unstarted","suite":"workflow-fixture",
            "scope":"case","selection":1,"requested":["check-issues"],
            "observed":[],"completed":[],"sources":sources}]});
    f.put(&format!("{dir}/plan.json"),&result.to_string());
    let args: &[&str]=&["check-issues"];
    let mut command=f.command(COD,args);
    command.stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::piped());
    // Mutate only this synthetic index after every desk call and restore its
    // exact bytes before fail/pass/refresh. Canonical approved documents stay valid.
    let index_path=f.0.join("markdowns/issues.md");
    let approved_index=fs::read(&index_path).unwrap();
    if stale_index {
        let original=String::from_utf8(approved_index.clone()).unwrap();
        let (_,body)=original.split_once('\n').unwrap();
        let stale=format!("# Stale isolated fixture index\n{body}");
        assert_ne!(stale.as_bytes(),approved_index.as_slice());
        f.put(&format!("{dir}/index-submitted.txt"),&stale);
        f.put("markdowns/issues.md",&stale);
    }
    let observed:std::io::Result<(u32,std::process::Output)>=(||{
        let child=command.spawn()?;
        let pid=child.id();
        Ok((pid,child.wait_with_output()?))
    })();
    fs::write(&index_path,&approved_index).unwrap();
    assert_eq!(fs::read(&index_path).unwrap(),approved_index);
    let (pid,output)=observed.unwrap(); // restoration also precedes spawn/wait errors
    let finished=utc();
    let passed=output.status.success();
    f.put(&format!("{dir}/stdout.log"),&String::from_utf8(output.stdout.clone()).unwrap());
    f.put(&format!("{dir}/stderr.log"),&String::from_utf8(output.stderr.clone()).unwrap());
    f.put(&format!("{dir}/child.json"),&json!({"fixture":true,"pid":pid,
        "command":"check-issues","arguments":args,"code":output.status.code(),"waited":true,
        "streamsClosed":true,"startedUtc":started,"finishedUtc":finished}).to_string());
    assert!(pid>0);
    if passed {
        assert!(output.stderr.is_empty(),"{output:?}");
        let _:Value=serde_json::from_slice(&output.stdout).unwrap();
    } else {
        assert!(String::from_utf8_lossy(&output.stderr).contains("Issue index differs from the generated presentation"),
            "the real child must reject the exact stale-index error: {output:?}");
    }
    result["result"]=json!(if passed {"pass"} else {"fail"});
    result["finishedUtc"]=json!(finished);
    let row=&mut result["selections"][0];
    row["result"]=json!(if passed {"pass"} else {"fail"});
    row["startedUtc"]=json!(started);row["finishedUtc"]=json!(finished);
    row["work"]=json!("1-workflow-fixture");
    row["observed"]=json!(["check-issues"]);
    row["completed"]=if passed {json!(["check-issues"])} else {json!([])};
    f.put(&format!("{dir}/selection-1.json"),&row.to_string());
    let receipt=format!("{dir}/result.json");
    f.put(&receipt,&result.to_string());
    (receipt,result)
}

fn take(f: &Fixture, token: &str, release: &str) {
    let line=f.grant_line(token,release);
    f.put(".data/team/Queue.md",&format!("# Queue\n## MAIN releases\n{line}\n<!-- end MAIN releases -->\n{}",support::QUEUE));
    f.ok(COD,&["take",ID,token,&f.queue(),release]);
}

#[test]
fn canonical_issue_executes_failure_then_recovery_before_matched_pass_and_release() {
    let f=fixture();
    let request=f.ok(COD,&["request",OVERVIEW]);
    let id=request["posted"].as_str().unwrap();
    f.ok(CLA,&["reply",id,"released","release:CHECK-1",VERIFY,OVERVIEW]);
    let status=f.ok(COD,&["status"]);
    f.ok(COD,&["accept",id,status["reply_key"].as_str().unwrap(),&f.queue()]);
    let claim=f.ok(CLA,&["checkout",ID,&f.key(ID),REPAIR]);
    let token=claim["claim"]["token"].as_str().unwrap();
    // A real checked-out document consumed by the child, not an unrelated file.
    f.put(REPAIR,"# Repair\n\n[Overview](README.md)\n\n## 2027-01-01 — Fixture repair owner\n\nReal reviewed fixture change, consumed by check-issues.\n");
    f.ok(CLA,&["refresh",ID,token,&f.key(ID)]);
    f.ok(CLA,&["ready",ID,token,SELECTOR,REPAIR]);
    take(&f,token,"CHECK-1");
    let (failed,first)=execute(&f,"Fixture-Failed",true);
    assert_eq!(first["result"],"fail");
    f.no(COD,&["pass",ID,token,"CHECK-1",&failed],"ordinary");
    f.ok(COD,&["fail",ID,token,"CHECK-1",VERIFY]);
    assert_eq!(f.ok(COD,&["issues",ID])["claim"]["owner"],CLA);
    f.no(COD,&["take",ID,token,&f.queue(),"CHECK-1"],"mark the fix ready");
    let failed_original=fs::read(f.0.join(&failed)).unwrap();
    f.put(REPAIR,"# Repair\n\n[Overview](README.md)\n\n## 2027-01-01 — Fixture repair owner\n\nReviewed recovery document; restore the generated index for retry.\n");
    f.ok(CLA,&["refresh",ID,token,&f.key(ID)]);
    f.ok(CLA,&["ready",ID,token,SELECTOR,REPAIR]);
    take(&f,token,"CHECK-2");
    let (passed,second)=execute(&f,"Fixture-Recovered",false);
    assert_eq!(second["result"],"pass");
    // The original failed attempt cannot be passed off as this recovery.
    f.no(COD,&["pass",ID,token,"CHECK-2",&failed],"ordinary");
    let accepted=f.ok(COD,&["pass",ID,token,"CHECK-2",&passed]);
    assert_eq!(accepted["claim"]["receipt"]["path"],passed);
    assert_eq!(accepted["claim"]["receipt"]["requires_independent_review"],true);
    assert_eq!(fs::read(f.0.join(&failed)).unwrap(),failed_original);
    assert_eq!(f.ok(COD,&["issues",ID])["open"],true); // no product/issue closure credit
    f.ok(CLA,&["release",ID,token,REVIEW]);
    assert!(f.ok(COD,&["issues",ID])["claim"].is_null());
    let root=f.0.clone();
    assert!(root.join(".data/validation/verification/Fixture-Recovered/child.json").is_file());
    fs::remove_dir_all(&root).unwrap(); // only this support-created synthetic checkout
    assert!(!root.exists());
}
