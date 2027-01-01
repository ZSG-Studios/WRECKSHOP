mod joint_fixture;
use joint_fixture::Batch;

#[test]
fn result_cannot_replace_the_missing_second_original() {
    let batch = Batch::pair();
    batch.write();
    batch.omit_second();
    batch.refused("selection-2.json");
}
