mod joint_fixture;
use joint_fixture::Batch;

#[test]
fn an_identical_pin_cannot_repeat_within_one_selection() {
    let mut batch = Batch::pair();
    let pins = batch.result["selections"][1]["sources"]
        .as_array_mut()
        .unwrap();
    pins.push(pins[0].clone());
    batch.write();
    batch.refused("source binding: tools/index.lua");
}
