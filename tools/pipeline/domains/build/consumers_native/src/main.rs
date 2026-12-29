//! Offline build evidence shared by the Lua launchers. The helper never invokes a shell.
use chrono::{DateTime, NaiveDateTime, Utc, Timelike};
use regex::Regex;
use serde_json::{Value as V, json};
use sha2::{Digest, Sha256};
use std::{collections::{BTreeMap,BTreeSet}, env, fs, io::Write, path::{Path,PathBuf},
    process::{Command,Stdio}, time::{Duration,Instant,SystemTime}, thread};
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
macro_rules! require {
    ($ok:expr, $($msg:tt)*) => { if !($ok) {return Err(format!($($msg)*).into())} }
}
mod history;
mod slot;
mod history_cases;
mod consumers;
mod controls;
mod receipts;
mod built;

const REGISTRY: &str = "tools/tests/suites/build-consumers";
fn read(path: impl AsRef<Path>) -> Result<V> {
    Ok(serde_json::from_reader(fs::File::open(path)?)?)
}
fn string(value: &V) -> Result<&str> { value.as_str().ok_or_else(|| "expected a string".into()) }
fn array(value: &V) -> Result<&[V]> { value.as_array().map(Vec::as_slice).ok_or_else(|| "expected an array".into()) }
fn upper_hex(bytes: [u8; 32]) -> String {
    use std::fmt::Write as _;
    let mut text = String::with_capacity(64);
    for byte in bytes {
        write!(&mut text, "{byte:02X}").expect("writing to String cannot fail");
    }
    text
}
fn sha(bytes: impl AsRef<[u8]>) -> String { upper_hex(Sha256::digest(bytes).into()) }
fn digest_reader(mut input: impl std::io::Read) -> Result<String> {
    let mut hash = Sha256::new();
    let mut buffer = [0; 64 * 1024];
    loop {
        match input.read(&mut buffer) {
            Ok(0) => break,
            Ok(count) => hash.update(&buffer[..count]),
            Err(error) if error.kind() == std::io::ErrorKind::Interrupted => continue,
            Err(error) => return Err(error.into()),
        }
    }
    Ok(upper_hex(hash.finalize().into()))
}
fn digest(path: &Path) -> Result<String> {
    ordinary(path)?;
    digest_reader(fs::File::open(path)?)
}
// The lifecycle producer requires private files for slot registrations and
// website contents. Cargo may hard-link its images, which use digest instead.
fn private_file(path:&Path)->Result<fs::File>{
    ordinary(path)?;
    let input=fs::File::open(path)?;
    let meta=input.metadata()?;
    require!(meta.is_file(),"expected file {}",path.display());
    #[cfg(unix)] {
        use std::os::unix::fs::MetadataExt;
        require!(meta.nlink()==1,"linked file {}",path.display());
    }
    #[cfg(windows)] {
        use std::os::windows::io::AsRawHandle;
        use windows_sys::Win32::Storage::FileSystem::{GetFileInformationByHandle,BY_HANDLE_FILE_INFORMATION};
        let mut info=std::mem::MaybeUninit::<BY_HANDLE_FILE_INFORMATION>::uninit();
        // The handle is borrowed from input. Only success initializes the structure.
        if unsafe{GetFileInformationByHandle(input.as_raw_handle(),info.as_mut_ptr())}==0 {
            return Err(std::io::Error::last_os_error().into());
        }
        require!(unsafe{info.assume_init()}.nNumberOfLinks==1,"linked file {}",path.display());
    }
    Ok(input)
}
fn now() -> DateTime<Utc> { SystemTime::now().into() }
fn ordinary(path: &Path) -> Result<()> {
    require!(path.is_absolute(), "expected an absolute path: {}", path.display());
    for dir in path.ancestors() {
        let meta = fs::symlink_metadata(dir)?;
        require!(!meta.is_symlink() && (meta.is_file() || meta.is_dir()), "linked or special entry: {}", dir.display());
        #[cfg(windows)] {
            use std::os::windows::fs::MetadataExt;
            require!(meta.file_attributes() & 0x400 == 0, "reparse point: {}", dir.display());
        }
    }
    Ok(())
}
fn directory(path: &Path) -> Result<()> {
    if !path.try_exists()? {
        directory(path.parent().ok_or("missing root")?)?;
        if let Err(e) = fs::create_dir(path) {
            if e.kind()!=std::io::ErrorKind::AlreadyExists {return Err(e.into())}
        }
    }
    ordinary(path)?;
    require!(path.is_dir(), "not a directory: {}",path.display());
    Ok(())
}
fn safe(name: &str) -> Result<()> {
    require!(name.split('/').all(|part| !matches!(part,""|"."|"..") && !part.contains(['\\',':','\0'])),
        "invalid relative input {name}");
    Ok(())
}
fn publish(path: &Path, data: &V) -> Result<()> {
    directory(path.parent().ok_or("missing parent")?)?;
    if path.try_exists()? {ordinary(path)?}
    let tmp=path.with_extension(format!("{}-{}.tmp",std::process::id(),now().timestamp_nanos_opt().ok_or("invalid clock")?));
    let mut f=fs::File::create_new(&tmp)?;
    f.write_all(&serde_json::to_vec_pretty(data)?)?;
    f.sync_all()?;
    drop(f);
    fs::rename(tmp,path)?;
    Ok(())
}
fn git(root: &Path, request:&V, args: &[&str]) -> Result<Vec<u8>> {
    let program=Path::new(string(&request["git"])?);
    require!(program.is_absolute()&&program.file_stem().and_then(|v|v.to_str()).is_some_and(|v|v.eq_ignore_ascii_case("git"))&&
        request["gitSha"]==digest(program)?,"unbound evidence Git executable");
    let output=Command::new(program).current_dir(root).args(["--no-optional-locks","-c","core.quotepath=off"])
        .args(args).env_remove("GIT_DIR").env_remove("GIT_WORK_TREE").env_remove("GIT_INDEX_FILE").output()?;
    require!(request["gitSha"]==digest(program)?,"evidence Git executable changed");
    require!(output.status.success(),"git {} failed: {}",args[0],String::from_utf8_lossy(&output.stderr));
    Ok(output.stdout)
}
struct Context { root:PathBuf, data:PathBuf, work:PathBuf, inventory:V, request:V }
impl Context {
    fn load(request: V)->Result<Self> {
        let root=PathBuf::from(string(&request["root"])?);
        ordinary(&root)?;
        let work=PathBuf::from(string(&request["work"])?);
        ordinary(&work)?;
        let data=slot::data(&root,&request,&work)?;
        let relative=work.strip_prefix(&data)?;
        require!(relative.components().all(|c|matches!(c,std::path::Component::Normal(_))) &&
            (relative.starts_with("testing")||relative.starts_with("tmp")||relative.starts_with("validation")),
            "case work must stay beneath the workspace evidence root");
        let owner=String::from_utf8(git(&root,&request,&["rev-parse","--show-toplevel"])?)?;
        require!(root.canonicalize()? == Path::new(owner.trim()).canonicalize()?,"wrong checkout");
        let inventory=read(root.join(REGISTRY).join("inventory.json"))?;
        let current=read(root.join("tools/tests/expected.json"))?;
        for (table,key) in [("Subjects","Id"),("Packages","Path")] {
            for item in array(&inventory[table])?.iter().filter(|row|row["State"]=="current"){
                require!(array(&current[table])?.iter().filter(|v|v["State"]=="current" && v[key]==item[key]).count()==1,
                    "subject absent or ambiguous in live inventory {}",item[key]);
            }
        }
        Ok(Self{root,data,work,inventory,request})
    }
}
fn main()->Result<()> {
    let args:Vec<_>=env::args().collect();
    match args.get(1).map(String::as_str) {
        Some("claim-worker") if args.len()==4 && slot::primary() => return history_cases::worker(Path::new(&args[2]),&args[3],60000),
        Some("refusal-fixture") if args.len()==3 && slot::primary() => {
            match args[2].as_str() {
                "pass"=>return Ok(()),
                "hung"=>thread::sleep(Duration::from_secs(60)),
                "reason"=>println!("bad tag"),
                _=>println!("crash"),
            }
            std::process::exit(1)
        },
        Some("request") if args.len()==3 => {},
        _=>return Err("expected an evidence request file".into()),
    }
    let request=Path::new(&args[2]);
    ordinary(request)?;
    let ctx=Context::load(read(request)?)?;
    require!(request==ctx.work.join("request.json"),"wrong request path");
    let id=string(&ctx.request["id"])?;
    let spec=&ctx.request["spec"];
    let suite=string(&ctx.request["suite"])?;
    let mut proof=json!({"id":id,"result":"pass"});
    if suite=="build-consumers-built" {proof["nativeImages"]=built::images(&ctx,id)?;}
    let result=match suite {
        "build-run-history"=>history_cases::run(&ctx,id,spec)?,
        "build-consumers"=>controls::run(&ctx,id,spec)?,
        "build-consumers-built"=>built::run(&ctx,id,spec)?,
        "history"=>history::command(&ctx,id,spec)?,
        "consumers"=>consumers::production(&ctx,id,spec)?,
        name=>return Err(format!("unknown evidence suite {name}").into()),
    };
    slot::active(&ctx)?;
    if suite=="build-consumers-built" {
        require!(proof["nativeImages"]==built::images(&ctx,id)?,"native image changed during {id}");
    }
    proof["observed"]=result;
    publish(&ctx.work.join("observed.json"),&proof)?;
    Ok(())
}
