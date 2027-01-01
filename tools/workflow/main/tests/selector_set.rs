mod support;

use serde_json::json;
use support::*;

const QUEUE_PATH: &str = ".data/team/Queue.md";
const LEGACY_ISSUE: &str = "WS-652";
const FIRST_CASE: &str = "native-rust-server/replaced-connection-is-disconnected";
const SECOND_CASE: &str = "launch-terminal/worker-lifetime-replaced-leave";
const THIRD_CASE: &str = "layout/rust-test-inventory";
const SET_RELEASE: &str = "CHECK-1";
const SINGLE_RELEASE: &str = "CHECK-2";

fn put_releases(f: &Fixture, ordered: &str, single: &str) {
    f.put(
        QUEUE_PATH,
        &format!("# Queue\n## MAIN releases\n{ordered}\n{single}\n<!-- end MAIN releases -->\n{QUEUE}"),
    );
}

#[test]
fn literal_selector_set_requires_exact_order_and_groups_each_member() {
    let f = Fixture::new();
    f.lead();
    let token = f.edit();
    let pair = format!("{FIRST_CASE}+{SECOND_CASE}");
    let ordered = format!("{pair}+{THIRD_CASE}");
    let reversed = format!("{THIRD_CASE}+{SECOND_CASE}+{FIRST_CASE}");
    let legacy_file = "game/other.rs";
    let single_token = f.ok(COD, &["checkout", LEGACY_ISSUE, &f.key(LEGACY_ISSUE), legacy_file])
        ["claim"]["token"]
        .as_str()
        .unwrap()
        .to_owned();
    f.put(legacy_file, "single case repair");
    f.ok(COD, &["ready", LEGACY_ISSUE, &single_token, CASE, "legacy single selector"]);

    let initial = f.ok(COD, &["plan"]);
    assert_eq!(initial["by_selector"], json!({ (CASE): [ID, LEGACY_ISSUE] }));
    let mut members: Vec<_> = (0..15)
        .map(|i| format!("{i:03}{}/{}", "s".repeat(125), "c".repeat(128)))
        .collect();
    members.push(format!("{}/{}", "t".repeat(128), "c".repeat(97)));
    let at_limit = members.join("+");
    assert_eq!(at_limit.len(), 4096);
    let over_limit = format!("{at_limit}c");
    assert_eq!(over_limit.len(), 4097);
    f.ok(CLA, &["ready", ID, &token, &at_limit, "maximum selector set"]);
    let maximum_link = f.grant_line(&token, SET_RELEASE);
    assert_eq!(maximum_link.split(' ').nth(5), Some(at_limit.as_str()));

    f.ok(CLA, &["ready", ID, &token, &pair, "ordered selector pair"]);
    f.ok(CLA, &["ready", ID, &token, &ordered, "ordered selector set"]);

    let malformed = [
        String::new(),
        "---/._-".to_owned(),
        format!("{CASE}+{CASE}"),
        format!("{pair}+{FIRST_CASE}"),
        over_limit,
        format!("{CASE}++{SECOND_CASE}"),
        format!("+{ordered}"),
        format!("{ordered}+"),
        format!("{CASE}+launch-terminal/"),
        format!("{CASE}+/case"),
        format!("{CASE}+---/case"),
        format!("{CASE}+suite/._-"),
        format!("{CASE},{SECOND_CASE}"),
    ];
    for selector in &malformed {
        f.no(CLA, &["ready", ID, &token, selector, "invalid selector set"], "suite/case");
    }

    let plan = f.ok(COD, &["plan"]);
    assert_eq!(plan["execution_authority"], false);
    assert_eq!(plan["ready"].as_array().unwrap().len(), 2);
    let set_entry = plan["ready"]
        .as_array()
        .unwrap()
        .iter()
        .find(|row| row["id"] == ID)
        .unwrap();
    assert_eq!(set_entry["selector"].as_str(), Some(ordered.as_str()));
    assert_eq!(
        plan["by_selector"],
        json!({ (CASE): [LEGACY_ISSUE], (FIRST_CASE): [ID], (SECOND_CASE): [ID], (THIRD_CASE): [ID] })
    );

    let link = f.ok(COD, &["link", ID, &token, SET_RELEASE]);
    assert_eq!(link["execution_authority"], false);
    let exact = link["line"].as_str().unwrap();
    let fields: Vec<_> = exact.split(' ').collect();
    assert_eq!(fields.len(), 8);
    assert_eq!(&fields[..6], &["-", "RELEASE", SET_RELEASE, ID, token.as_str(), ordered.as_str()]);
    assert_eq!(fields[6], set_entry["binding"].as_str().unwrap());

    let single_link = f.ok(COD, &["link", LEGACY_ISSUE, &single_token, SINGLE_RELEASE]);
    assert_eq!(single_link["execution_authority"], false);
    let single = single_link["line"].as_str().unwrap();
    for selector in [reversed.as_str(), pair.as_str(), FIRST_CASE] {
        let altered = exact.replacen(&ordered, selector, 1);
        put_releases(&f, &altered, single);
        f.no(COD, &["take", ID, &token, &f.queue(), SET_RELEASE], "named RELEASE");
    }
    // An exact row must not mask a malformed selector on another active row.
    for selector in &malformed {
        let altered = single.replacen(CASE, selector, 1);
        put_releases(&f, exact, &altered);
        f.no(COD, &["take", ID, &token, &f.queue(), SET_RELEASE], "named RELEASE");
    }

    put_releases(&f, exact, single);
    let picked = f.ok(COD, &["take", ID, &token, &f.queue(), SET_RELEASE]);
    assert_eq!(picked["claim"]["job"]["release"], SET_RELEASE);
    assert_eq!(picked["claim"]["fix"]["selector"].as_str(), Some(ordered.as_str()));
    let legacy = f.ok(COD, &["take", LEGACY_ISSUE, &single_token, &f.queue(), SINGLE_RELEASE]);
    assert_eq!(legacy["claim"]["job"]["release"], SINGLE_RELEASE);
    assert_eq!(legacy["claim"]["fix"]["selector"], CASE);
}
