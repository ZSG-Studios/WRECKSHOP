mod joint_fixture;
use joint_fixture::Batch;
use serde_json::json;

#[test]
fn a_passing_master_cannot_override_a_failed_selection() {
    let mut batch = Batch::pair();
    let row = &mut batch.result["selections"][1];
    row["result"] = json!("fail");
    row["completed"] = json!([]);
    batch.write();
    batch.refused("Selection 2 did not complete");
}
