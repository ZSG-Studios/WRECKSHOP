#[test]
fn different_player_admission_preserves_existing_owner() {
    use crate::server::{
        live::AuthorityFact,
        sessions::profiles::{self, RequestedDisplayName, RequestedProfiles, SessionRoster},
    };
    use lightyear::prelude::{
        Connected, PeerId, RemoteId,
        server::{ClientOf, TokenUserData},
    };
    #[cfg(not(windows))]
    use std::collections::BTreeMap;

    let mut app = App::new();
    app.add_message::<AuthorityFact>();
    let requested_name = RequestedDisplayName(String::from("Alex"));
    #[cfg(not(windows))]
    let profiles = RequestedProfiles(BTreeMap::from([
        (7, requested_name.clone()),
        (8, requested_name.clone()),
    ]));
    #[cfg(all(windows, feature = "server"))]
    let profiles: RequestedProfiles = {
        use crate::runtime::launch::{Launch, requested_profiles};
        use std::{ffi::OsString, fs, io::Write, path::PathBuf, time::SystemTime};

        struct ProfileFixture(PathBuf);
        impl ProfileFixture {
            fn write(&self, name: &str, bytes: &[u8]) -> PathBuf {
                let file = self.0.join(name);
                let mut output = fs::OpenOptions::new()
                    .write(true)
                    .create_new(true)
                    .open(&file)
                    .unwrap();
                output.write_all(bytes).unwrap();
                output.sync_all().unwrap();
                file
            }
        }
        impl Drop for ProfileFixture {
            fn drop(&mut self) {
                for name in ["profiles.json", "invalid-id.json", "duplicate-id.json"] {
                    let _ = fs::remove_file(self.0.join(name));
                }
                let _ = fs::remove_dir(&self.0);
            }
        }

        let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .parent().unwrap().join(".data/testing/authority-profiles");
        fs::create_dir_all(&root).unwrap();
        let nonce = SystemTime::now().duration_since(SystemTime::UNIX_EPOCH).unwrap().as_nanos();
        let fixture = (0..64).find_map(|attempt| {
            let directory = root.join(format!("{}-{nonce}-{attempt}", std::process::id()));
            match fs::create_dir(&directory) {
                Ok(()) => Some(ProfileFixture(directory)),
                Err(error) if error.kind() == std::io::ErrorKind::AlreadyExists => None,
                Err(error) => panic!("profile fixture allocation failed: {error}"),
            }
        }).expect("profile fixture allocation collided");
        let file = fixture.write("profiles.json", br#"{"SchemaVersion":1,"Profiles":[{"PlayerId":7,"RequestedDisplayName":"Alex"},{"PlayerId":8,"RequestedDisplayName":"Alex"}]}"#);
        let args: Vec<OsString> = vec![
            "--host".into(), "movement".into(), "127.0.0.1:0".into(),
            fixture.0.join("session").into_os_string(), "--requested-profiles".into(),
            file.clone().into_os_string(),
        ];
        assert!(crate::validate_profile_selection(&args, false).is_ok());
        assert!(crate::validate_profile_selection(&args, true).is_err());
        let mut wrapped: Vec<OsString> = vec![
            "--gameplay-fixture".into(), "zero".into(), "Host".into(), "--".into(),
        ];
        wrapped.extend(args.iter().cloned());
        assert!(crate::validate_profile_selection(&wrapped, false).is_err());
        let mut missing_path = args.clone();
        missing_path.pop();
        assert!(Launch::parse(&missing_path).is_err());
        let mut extra_tail = args.clone();
        extra_tail.push("--requested-profiles".into());
        extra_tail.push(file.clone().into_os_string());
        assert!(Launch::parse(&extra_tail).is_err());
        let Launch::HostWithProfiles { config, profiles_file } = Launch::parse(&args).unwrap() else {
            panic!("ordinary requested-profile Host was not selected");
        };
        assert_eq!(config.experience, "movement");
        assert_eq!(profiles_file, file);
        let loaded = requested_profiles::load(&profiles_file).unwrap();
        let invalid = fixture.write("invalid-id.json", br#"{"SchemaVersion":1,"Profiles":[{"PlayerId":0,"RequestedDisplayName":"Alex"}]}"#);
        assert!(requested_profiles::load(&invalid).is_err());
        let duplicate = fixture.write("duplicate-id.json", br#"{"SchemaVersion":1,"Profiles":[{"PlayerId":7,"RequestedDisplayName":"Alex"},{"PlayerId":7,"RequestedDisplayName":"Alex"}]}"#);
        assert!(requested_profiles::load(&duplicate).is_err());
        loaded
    };
    assert_eq!(profiles.0.len(), 2);
    assert_eq!(profiles.0.get(&7), Some(&requested_name));
    assert_eq!(profiles.0.get(&8), Some(&requested_name));
    app.insert_resource(profiles);
    profiles::install(&mut app);
    let mut a = Authority::new(SessionPolicy(7));
    let p = app.world_mut().spawn((
        ClientOf,
        RemoteId(PeerId::Netcode(9)),
        TokenUserData(auth(7, 9)),
        ProtocolApproval::compare(9, 1, 1, [1; 32], [1; 32]).unwrap(),
    )).insert(Connected).id();
    let first = edges::admit_connected_for_test(&mut a, app.world_mut(), p, 1).unwrap();
    assert_eq!(first.player, 7);
    // Preserve fixture(7)'s setup, after the genuine first admission.
    a.collect(1).unwrap();
    a.observe_pose(750).unwrap();
    a.owner = Some(7);
    a.intents.insert(7, -1);
    a.players.get_mut(&7).unwrap().steps = 4;
    a.players.get_mut(&7).unwrap().hits = 1;
    app.world_mut().run_schedule(FixedUpdate);
    {
        let roster = app.world().resource::<SessionRoster>();
        let existing = roster.player(7).unwrap();
        assert_eq!(existing.peer, p);
        assert_eq!(existing.epoch, first.generation);
        assert_eq!(existing.requested_display_name.as_ref(), Some(&requested_name));
        assert!(roster.player(8).is_none());
    }
    let original = a.identity(p).unwrap();
    let request = a.prepare(p, 1, 1, 1, 750, false).unwrap();
    let player = a.players[&7];
    let revision = a.revision();
    let other = app.world_mut().spawn((
        ClientOf,
        RemoteId(PeerId::Netcode(10)),
        TokenUserData(auth(8, 10)),
        ProtocolApproval::compare(10, 1, 1, [1; 32], [1; 32]).unwrap(),
    )).insert(Connected).id();
    let admitted = edges::admit_connected_for_test(&mut a, app.world_mut(), other, 1).unwrap();
    app.world_mut().run_schedule(FixedUpdate);
    assert_eq!(admitted.player, 8);
    assert_eq!(admitted.replaced_attempt, None);
    assert_eq!(a.identity(p), Some(original));
    assert_eq!(a.owner(), Some(7));
    assert_eq!(a.revision(), revision);
    assert_eq!(a.players[&7].steps, player.steps);
    assert_eq!(a.players[&7].hits, player.hits);
    assert_eq!(a.players[&7].generation, player.generation);
    assert_eq!(a.pending.as_ref(), Some(&request));
    assert_ne!(p, other);
    assert_eq!(a.identity(other), Some(admitted));
    {
        let roster = app.world().resource::<SessionRoster>();
        let existing = roster.player(7).unwrap();
        let joined = roster.player(8).unwrap();
        assert_eq!((existing.peer, existing.epoch), (p, original.generation));
        assert_eq!((joined.peer, joined.epoch), (other, admitted.generation));
        assert_eq!(existing.requested_display_name.as_ref(), Some(&requested_name));
        assert_eq!(joined.requested_display_name, existing.requested_display_name);
    }
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    assert_eq!(commit.player, 7);
    assert_eq!(a.players[&7].steps, player.steps + 1);
    assert_eq!(a.players[&8].steps, 0);
    assert_eq!(a.players[&8].hits, 0);
    assert_eq!(a.players[&7].generation, player.generation);
    assert_eq!(a.owner(), Some(7));
}
