mod joint_fixture;
use joint_fixture::Batch;

#[test]
fn both_originals_cover_the_repair_in_request_order() {
    let batch = Batch::pair();
    batch.write();
    batch.accepted([2, 1]);
}
