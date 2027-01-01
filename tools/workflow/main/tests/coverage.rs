mod support;
use serde_json::Value;
use std::fs;
use support::*;

#[test]
fn unchanged_pin_cannot_stand_in_for_a_missing_or_deleted_repair() {
    for deleted in [false, true] {
        let f = Fixture::new();
        f.lead();
        let shared = ".cargo/config.toml";
        f.put(shared, "shared input");
        let checkout = f.ok(CLA, &["checkout", ID, &f.key(ID), FILE, shared]);
        let token = checkout["claim"]["token"].as_str().unwrap();
        if deleted {
            fs::remove_file(f.0.join(FILE)).unwrap();
        } else {
            f.put(FILE, "after");
        }
        f.ok(
            CLA,
            &["ready", ID, token, CASE, "require the changed source"],
        );
        f.take(token);
        f.original("pass");
        let pass = &["pass", ID, token, "CHECK-1", RES];
        if !deleted {
            for name in ["plan.json", "result.json", "selection-1.json"] {
                let path = format!("{DIR}/{name}");
                let mut v: Value =
                    serde_json::from_slice(&fs::read(f.0.join(&path)).unwrap()).unwrap();
                let entry = if name == "selection-1.json" {
                    &mut v
                } else {
                    &mut v["selections"][0]
                };
                let sources = entry["sources"].as_array_mut().unwrap();
                sources.retain(|row| row["path"] == shared);
                assert_eq!(sources.len(), 1);
                f.put(&path, &v.to_string());
            }
        }
        f.no(COD, pass, "Pending independent proof");
        let state = f.ok(CLA, &["issues", ID]);
        let claim = &state["claim"];
        assert!(claim["receipt"].is_null() && claim["job"].is_object());
        if !deleted {
            f.original("pass");
            assert_eq!(f.ok(COD, pass)["claim"]["receipt"]["selection"], 1);
        }
    }
}
