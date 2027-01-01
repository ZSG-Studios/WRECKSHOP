mod joint_fixture;
use joint_fixture::Batch;

#[test]
fn a_different_valid_second_leaf_does_not_match_the_result() {
    let batch = Batch::pair();
    batch.write();
    let mut second = batch.result["selections"][1].clone();
    second["sources"][0]["sha256"] = batch.result["selections"][0]["sources"][0]["sha256"].clone();
    batch.replace_second(&second);
    batch.refused("Selection and original result disagree");
}
