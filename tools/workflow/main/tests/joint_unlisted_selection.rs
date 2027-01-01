mod joint_fixture;
use joint_fixture::Batch;
use serde_json::json;

#[test]
fn an_unrequested_suite_with_the_same_case_id_cannot_supply_a_changed_pin() {
    let mut batch = Batch::pair();
    let rows = batch.result["selections"].as_array_mut().unwrap();
    let mut sibling = rows[1].clone();
    sibling["suite"] = json!("other");
    sibling["work"] = json!("3-other");
    sibling["selection"] = json!(3);
    rows.push(sibling);
    rows[1]["sources"].as_array_mut().unwrap().remove(0);
    batch.write();
    batch.refused("Pending independent proof for changed source");
}
