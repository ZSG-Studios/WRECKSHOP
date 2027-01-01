mod support;
#[path = "support/grant_fixture.rs"]
mod grant_fixture;
use grant_fixture::{HISTORY, PATH, refused, section};
use support::{COD, Fixture, ID};

#[test]
fn current_section_precedes_resume_and_allows_one_batch_for_two_issues() {
    let f = Fixture::new();
    f.lead();
    let token = f.edit();
    let row = f.grant_line(&token, "CHECK-1");
    let other = row.replace(ID, "WS-652").replace(&token, "other-checkout");
    let both = section(&format!("{other}\n{row}"));
    let prefix = "# Queue\n\n**To Claude Code MAIN from Codex MAIN** Pending handoff.\n\n";

    // A grant below the resumption belongs to history, even with the same identities.
    refused(&f, &token, &format!("{prefix}{HISTORY}{both}"));
    refused(&f, &token, &format!("{prefix}{row}\n{HISTORY}"));
    refused(&f, &token, &format!("**REVOKED CHECK-1**\n{both}{HISTORY}"));
    refused(
        &f,
        &token,
        &format!("{both}**Withdrawn CHECK-1:**\n{HISTORY}"),
    );
    f.put(
        PATH,
        &format!("{prefix}{both}\n{HISTORY}").replace('\n', "\r\n"),
    );
    f.ok(COD, &["take", ID, &token, &f.queue(), "CHECK-1"]);
}
