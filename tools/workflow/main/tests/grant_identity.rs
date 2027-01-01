mod support;
#[path = "support/grant_fixture.rs"]
mod grant_fixture;
use grant_fixture::{HISTORY, PATH, refused, section};
use support::{CASE, CLA, COD, FILE, Fixture, ID};

#[test]
fn require_current_issue_checkout_selector_fix_and_handoff_in_the_same_row() {
    let f = Fixture::new();
    f.lead();
    let token = f.edit();
    let row = f.grant_line(&token, "CHECK-1");
    let fields: Vec<_> = row.split(' ').collect();
    assert_eq!(fields.len(), 8);
    let binding = fields[6];
    assert_eq!(binding.len(), 64);
    let stale = if binding.starts_with('A') { "B" } else { "A" }.to_owned() + &binding[1..];
    for bad in [
        row.replace("CHECK-1", "CHECK-10"),
        row.replace(ID, "WS-652"),
        row.replace(&token, "old-checkout"),
        row.replace(CASE, "build-target/other"),
        row.replace(binding, &stale),
        row.replace(binding, &binding[1..]),
        row.replace(fields[7], "WS-MAIN-old"),
    ] {
        refused(&f, &token, &format!("{}{HISTORY}", section(&bad)));
    }
    // Resubmitting on the same checkout must invalidate the old grant.
    f.put(FILE, "second revision");
    f.ok(CLA, &["ready", ID, &token, CASE, "second revision"]);
    refused(&f, &token, &format!("{}{HISTORY}", section(&row)));
    let fresh = f.grant_line(&token, "CHECK-1");
    assert_ne!(row, fresh);
    f.put(PATH, &format!("{}{HISTORY}", section(&fresh)));
    f.ok(COD, &["take", ID, &token, &f.queue(), "CHECK-1"]);
}
