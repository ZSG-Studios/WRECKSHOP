mod joint_fixture;
use joint_fixture::Batch;
use serde_json::json;

#[test]
fn multiple_selectors_require_a_batch_with_valid_selection_scopes() {
    let mut batch = Batch::pair();
    for route in ["test-case", "test-suite"] {
        batch.result["route"] = json!(route);
        batch.write();
        batch.refused("Multiple selectors require an ordinary test-batch receipt");
    }

    batch.result["route"] = json!("test-batch");
    batch.result["selections"][1]["scope"] = json!("unknown");
    batch.write();
    batch.refused("Selection 2 did not complete");

    let second = &mut batch.result["selections"][1];
    second["scope"] = json!("case");
    for key in ["requested", "observed", "completed"] {
        second[key] = json!(["index", "companion"]);
    }
    batch.write();
    batch.refused("Selection 2 did not complete");

    // The same two completed IDs are legal in a suite selection.
    batch.result["selections"][1]["scope"] = json!("suite");
    batch.write();
    batch.accepted([2, 1]);
}
