mod joint_fixture;
use joint_fixture::Batch;
use serde_json::json;

#[test]
fn a_nearby_case_covering_the_same_sources_cannot_replace_the_target() {
    let mut batch = Batch::pair();
    for key in ["requested", "observed", "completed"] {
        batch.result["selections"][0][key] = json!(["presenter-extra"]);
    }
    batch.write();
    batch.refused("did not complete the requested case");
}
