#[test]
fn w24_detach_from_an_unequal_scale_keeps_an_unsheared_pose() {
    // Turned 90 degrees, B's Y axis lies along A's X axis and takes its stretch.
    let (parent, child) = stretched_parent_and_child(1.05, FRAC_PI_2);
    let mut world = world();
    let a = world.create(prop(1, None, parent)).unwrap();
    let b = world.create(prop(2, Some(a), child)).unwrap();
    world.detach(b).unwrap();
    world.update();
    assert_eq!(world.parent(b), Ok(None));

    let local = world.local(b).unwrap();
    // 2 + 1.05 * 1 along X.
    assert_close(local.translation.to_array(), [3.05, 3.0, 0.0]);
    assert_close(local.scale.to_array(), [1.0, 1.05, 1.0]);
    assert_close(
        local.rotation.to_array(),
        [0.0, 0.0, 0.707_106_77, 0.707_106_77],
    );
    // One metre up B's Y axis is 1.05 metres along negative X.
    let tip = world
        .pose(b)
        .unwrap()
        .transform_point([0.0, 1.0, 0.0].into());
    assert_close(tip.to_array(), [2.0, 3.0, 0.0]);
}
