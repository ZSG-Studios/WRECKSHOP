mod joint_fixture;
use joint_fixture::Batch;
use serde_json::json;

#[test]
fn two_exact_case_ids_can_share_a_single_original_suite_leaf() {
    let mut batch = Batch::new("client/index+client/presenter");
    let rows = batch.result["selections"].as_array_mut().unwrap();
    let second = rows.pop().unwrap();
    let row = &mut rows[0];
    row["scope"] = json!("suite");
    for key in ["requested", "observed", "completed"] {
        row[key] = json!(["presenter", "index"]);
    }
    row["sources"]
        .as_array_mut()
        .unwrap()
        .push(second["sources"][0].clone());
    batch.write();
    batch.accepted([1, 1]);
}
