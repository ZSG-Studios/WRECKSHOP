mod joint_fixture;
use joint_fixture::Batch;
use serde_json::json;

#[test]
fn the_same_requested_selector_cannot_identify_two_originals() {
    let mut batch = Batch::pair();
    let rows = batch.result["selections"].as_array_mut().unwrap();
    let mut repeated = rows[0].clone();
    repeated["selection"] = json!(3);
    repeated["work"] = json!("3-client");
    rows.push(repeated);
    batch.write();
    batch.refused("Ambiguous selection identity");
}
