mod support;
#[path = "support/grant_fixture.rs"]
mod grant_fixture;
use grant_fixture::{HISTORY, refused, section};
use support::{Fixture, ID};

#[test]
fn reject_missing_end_duplicate_sections_and_ambiguous_or_inactive_rows() {
    let f = Fixture::new();
    f.lead();
    let token = f.edit();
    let row = f.grant_line(&token, "CHECK-1");
    let block = section(&row);
    let duplicate_issue = row
        .replace("CHECK-1", "CHECK-2")
        .replace(&token, "next-token");
    let duplicate_token = row.replace(ID, "WS-652");
    let other = duplicate_token.replace(&token, "another-token");
    let digest = other.split(' ').nth(6).unwrap();
    for bad in [
        format!("## MAIN releases\n{row}\n"),
        format!("{block}{block}"),
        section(&format!("{row}\n{row}")),
        section(&format!("{row}\n{duplicate_issue}")),
        section(&format!("{row}\n{duplicate_token}")),
        section(&format!("{row}\n{}", other.replace(digest, "not-a-digest"))),
        section(&format!("{row}\n- REVOKED CHECK-1")),
        section(&format!("{row} completed")),
        section(&row.replace("- RELEASE ", "- PLANNED ")),
        section(&row.replace("- RELEASE ", "- RELEASE  ")),
        section(&row.replace("- RELEASE ", "- RELEASE\t")),
    ] {
        refused(&f, &token, &format!("{bad}{HISTORY}"));
    }
}
