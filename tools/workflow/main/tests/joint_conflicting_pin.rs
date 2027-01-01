mod joint_fixture;
use joint_fixture::Batch;

#[test]
fn a_shared_path_must_have_the_same_digest_in_both_rows() {
    let mut batch = Batch::pair();
    let rows = &mut batch.result["selections"];
    let other_hash = rows[0]["sources"][0]["sha256"].clone();
    rows[1]["sources"][1]["sha256"] = other_hash;
    batch.write();
    batch.refused("source binding: game/common.rs");
}
