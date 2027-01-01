//! Shared synthetic test-batch data. This module never reads the real checkout.
#![allow(dead_code)]

#[path = "../support/mod.rs"]
mod support;

use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::fs;
use support::*;

// The request deliberately names the second physical row first.
const PAIR: &str = "roles/index+client/presenter";
const INDEX: &str = "tools/index.lua";
const COMMON: &str = "game/common.rs";

pub struct Batch {
    f: Fixture,
    token: String,
    selector: &'static str,
    plan: Value,
    pub result: Value,
}

impl Batch {
    pub fn pair() -> Self {
        Self::new(PAIR)
    }

    pub fn new(selector: &'static str) -> Self {
        let f = Fixture::new();
        f.lead();
        f.put(INDEX, "old index");
        f.put(COMMON, "old common");
        let checkout = f.ok(CLA, &["checkout", ID, &f.key(ID), FILE, INDEX, COMMON]);
        let token = checkout["claim"]["token"].as_str().unwrap().to_owned();
        f.put(FILE, "new client");
        f.put(INDEX, "new index");
        f.put(COMMON, "new common");
        f.ok(CLA, &["ready", ID, &token, selector, "verify together"]);
        f.take(&token);

        // Reuse the fixture clock, checkout hashes and Windows run envelope.
        let mut result = f.original("pass");
        let bytes = fs::read(f.0.join(DIR).join("plan.json")).unwrap();
        let plan = serde_json::from_slice(&bytes).unwrap();
        let first = &result["selections"][0];
        let pin = |name: &str| {
            first["sources"]
                .as_array()
                .unwrap()
                .iter()
                .find(|pin| pin["path"] == name)
                .unwrap()
                .clone()
        };
        let row = |n: usize, suite: &str, case: &str, file: &str| {
            let mut row = first.clone();
            row["selection"] = json!(n);
            row["suite"] = json!(suite);
            row["work"] = json!(format!("{n}-{suite}"));
            row["sources"] = json!([pin(file), pin(COMMON)]);
            for key in ["requested", "observed", "completed"] {
                row[key] = json!([case]);
            }
            row
        };
        let rows = json!([
            row(1, "client", "presenter", FILE),
            row(2, "roles", "index", INDEX)
        ]);
        result["selections"] = rows;
        Self {
            f,
            token,
            selector,
            plan,
            result,
        }
    }

    pub fn write(&self) {
        let mut plan = self.plan.clone();
        plan["route"] = self.result["route"].clone();
        let mut pending = Vec::new();
        for row in self.result["selections"].as_array().unwrap() {
            pending.push(json!({
                "run": row["run"], "suite": row["suite"], "scope": row["scope"],
                "selection": row["selection"], "requested": row["requested"],
                "sources": row["sources"], "result": "unstarted", "observed": [], "completed": []
            }));
            let path = format!("{DIR}/selection-{}.json", row["selection"]);
            // Whitespace is part of each original's hash.
            self.f.put(&path, &format!("{row}\n"));
        }
        plan["selections"] = json!(pending);
        self.f.put(&format!("{DIR}/plan.json"), &plan.to_string());
        self.f.put(RES, &self.result.to_string());
    }

    pub fn omit_second(&self) {
        fs::remove_file(self.f.0.join(DIR).join("selection-2.json")).unwrap();
    }

    pub fn replace_second(&self, row: &Value) {
        self.f
            .put(&format!("{DIR}/selection-2.json"), &row.to_string());
    }

    pub fn refused(&self, reason: &str) {
        self.f
            .no(COD, &["pass", ID, &self.token, "CHECK-1", RES], reason);
        let issue = self.f.ok(CLA, &["issues", ID]);
        let claim = &issue["claim"];
        assert!(claim["receipt"].is_null());
        assert_eq!(claim["job"]["release"], "CHECK-1");
        assert_eq!(claim["fix"]["selector"], self.selector);
    }

    fn digest(&self, file: &str) -> String {
        let bytes = fs::read(self.f.0.join(DIR).join(file)).unwrap();
        Sha256::digest(bytes)
            .iter()
            .map(|b| format!("{b:02X}"))
            .collect()
    }

    pub fn accepted<const N: usize>(&self, numbers: [usize; N]) {
        assert_eq!(self.selector.split('+').count(), N);
        let reply = self.f.ok(COD, &["pass", ID, &self.token, "CHECK-1", RES]);
        assert_eq!(reply["claim"]["fix"]["selector"], self.selector);
        let receipt = &reply["claim"]["receipt"];
        let proofs: Vec<_> = self
            .selector
            .split('+')
            .zip(numbers)
            .map(|(id, n)| {
                json!({
                    "selector": id, "selection": n,
                    "selection_sha256": self.digest(&format!("selection-{n}.json"))
                })
            })
            .collect();
        assert_eq!(receipt["proofs"], json!(proofs));
        assert_eq!(receipt["plan_sha256"], self.digest("plan.json"));
        assert_eq!(receipt["sha256"], self.digest("result.json"));
        assert_eq!(receipt["unbound_files"], json!([]));
        assert_eq!(receipt["requires_independent_review"], true);
        let register = fs::read_to_string(self.f.0.join("markdowns/issues.md")).unwrap();
        assert_eq!(register, REGISTER);
    }
}
