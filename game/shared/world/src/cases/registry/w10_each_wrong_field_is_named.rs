#[test]
fn w10_each_wrong_field_is_named() {
    let mut registry = registry();
    let good = registry.insert(record(1));
    assert!(registry.resolve(good).is_ok());

    let two = NonZero::new(2).unwrap();
    let wrong = [
        (
            Handle {
                epoch: Epoch::fresh().unwrap(),
                ..good
            },
            HandleField::Epoch,
        ),
        (
            Handle {
                realm: Realm::Client,
                ..good
            },
            HandleField::Realm,
        ),
        (Handle { slot: 1, ..good }, HandleField::Slot),
        (
            Handle {
                generation: two,
                ..good
            },
            HandleField::Generation,
        ),
        (
            Handle {
                kind: Kind::Marker,
                ..good
            },
            HandleField::Kind,
        ),
        (
            Handle {
                owner: Owner(two),
                ..good
            },
            HandleField::Owner,
        ),
    ];
    for (handle, field) in wrong {
        assert_eq!(
            registry.resolve(handle).err(),
            Some(WorldError::Stale(field))
        );
    }
    assert!(registry.resolve(good).is_ok());
}
