mod joint_fixture;
use joint_fixture::Batch;
use serde_json::json;

#[test]
fn native_cases_share_one_original_on_either_side_of_launch_in_the_request() {
    let mut batch = Batch::new("native/close-old+launch/reconnect+native/keep-new");
    let rows = &mut batch.result["selections"];
    rows[0]["suite"] = json!("native");
    rows[0]["scope"] = json!("suite");
    rows[0]["work"] = json!("1-native");
    rows[1]["suite"] = json!("launch");
    rows[1]["work"] = json!("2-launch");
    for key in ["requested", "observed", "completed"] {
        rows[0][key] = json!(["keep-new", "close-old"]);
        rows[1][key] = json!(["reconnect"]);
    }
    batch.write();
    batch.accepted([1, 2, 1]);
}
