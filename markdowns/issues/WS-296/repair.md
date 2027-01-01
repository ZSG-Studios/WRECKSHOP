# Repair

[Overview](README.md)

## 2027-01-01 applied source extraction

The C27 assignment reference was eb71d739. No distinct commit for the unstaged extraction was created or claimed. Changed parent: game/runtime/launch/contact_denial_startup.rs. Checked preimage SHA-256 EF3F8964085DD8133751EB4CCD92D102FB8EBEB3F94B0FCF9F8AA1B16774018D; checked postimage BB331E1BB76F7E3AF3C6E460420973DFC53D10666E1B0B378663FEEF2C30A6F1. Removing only the inserted test-helper block reconstructs the recorded preimage hash. The production prefix preceding cfg(test) did not change.

Six private assertion functions now live in the existing tests parent. Each has the original decoder calls, inputs, ordering and assertions from its byte-identical client/server pair. The existing wire fixture is reused. Each original test remains in its own file and calls its corresponding assertion helper. There are no new test attributes, filters or registration rows.

Representative leaf change, with the original assertions moved without alteration to assert_contact_denial_host_bound_to_allocated_capture in the test parent:

```diff
 #[test]
 fn contact_denial_host_bound_to_allocated_capture() {
-    assert!(decode(&wire("Host", 12, 0, 9), 10, 11, 12).is_ok());
-    assert!(decode(&wire("Host", 13, 0, 9), 10, 11, 13).is_err());
+    assert_contact_denial_host_bound_to_allocated_capture();
 }
```

The same structural move applies to full-width client scope, original capture mismatch, extra fields/unknown role, wrong vector/missing script, and replacement attempt/zero scope. No expected outcome or refused input changed. The independent client-only decoded-original typed-presenter case is not part of this extraction.

## Changed physical leaf identities

Paths below are relative to game/runtime/launch/cases/contact_denial_startup/. Each keeps its original test name. Per-leaf original SHA-256 values were not retained in the handback and are Unknown; the identical original paired bodies were compared before extraction. Current after identities follow.

| Path | After SHA-256 |
| --- | --- |
| contact-denial-client-scope-is-full-width-correlation-only.rs | 83884D0CB53A0BA1CCDF66353D10DA5286FC98211DE61A46BC08C652EDED2DDF |
| contact-denial-host-bound-to-allocated-capture.rs | 2D021726DB8F690A0AD12BA1EFD990FDF2173F6407CAEBE6916A5F4D88A53969 |
| contact-denial-rejects-extra-fields-and-unknown-role.rs | D943D3A8D4CF58A72A7D156A3F80B88D0B54ACE3E4F283291DBB371C609A4918 |
| contact-denial-rejects-original-capture-mismatch.rs | BD01AD95083BCF30EB8FEB2A98EE7E5B1DD763019320DFE354FB22E9F9FE444B |
| contact-denial-rejects-replacement-attempt-and-zero-scope.rs | 29E1D2AF64F1464CE019A63837F50C202D04E9AAB57E493FF8CE3BB01305C02D |
| contact-denial-rejects-wrong-vector-and-missing-script.rs | 312020D324D83FFD358490690A0B3BBFFAC362515C0F93A712F999D674F6AAF8 |
| server-contact-denial-client-scope-is-full-width-correlation-only.rs | 83884D0CB53A0BA1CCDF66353D10DA5286FC98211DE61A46BC08C652EDED2DDF |
| server-contact-denial-host-bound-to-allocated-capture.rs | 2D021726DB8F690A0AD12BA1EFD990FDF2173F6407CAEBE6916A5F4D88A53969 |
| server-contact-denial-rejects-extra-fields-and-unknown-role.rs | D943D3A8D4CF58A72A7D156A3F80B88D0B54ACE3E4F283291DBB371C609A4918 |
| server-contact-denial-rejects-original-capture-mismatch.rs | BD01AD95083BCF30EB8FEB2A98EE7E5B1DD763019320DFE354FB22E9F9FE444B |
| server-contact-denial-rejects-replacement-attempt-and-zero-scope.rs | 29E1D2AF64F1464CE019A63837F50C202D04E9AAB57E493FF8CE3BB01305C02D |
| server-contact-denial-rejects-wrong-vector-and-missing-script.rs | 312020D324D83FFD358490690A0B3BBFFAC362515C0F93A712F999D674F6AAF8 |
