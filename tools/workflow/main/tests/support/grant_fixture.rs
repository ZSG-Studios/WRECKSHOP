use super::support::{COD, Fixture, ID};

pub(super) const PATH: &str = ".data/team/Queue.md";
pub(super) const HISTORY: &str = "**STAGE ONE RESUMED UNDER CLAUDE CODE**\n\
    **RELEASE CHECK-1 (complete, focused offline).**\n\
    **USER STOP historical**\n";

pub(super) fn section(rows: &str) -> String {
    format!("## MAIN releases\n{rows}\n<!-- end MAIN releases -->\n")
}

pub(super) fn refused(f: &Fixture, token: &str, queue: &str) {
    f.put(PATH, queue);
    f.no(
        COD,
        &["take", ID, token, &f.queue(), "CHECK-1"],
        "named RELEASE",
    );
}
