# Repair

[Overview](README.md)

2027-01-01 · J04 installed the single-selector repair at 2AC894F9, replacing A1628F87. J24 independently tied original Server inputs 1E07CD33 and Client inputs 294DAC2F to their valid, distinct publication receipts and common helper 2F0F32F8. The additional Client startup protocol explains the difference. The revised predicate checks role order, each role's digest and the shared helper. Equality is required only for the compact profile. The eight local controls cover ordinary equal and distinct inputs, compact equality and mismatch, common-helper mismatch, role crossing, missing source identity and restoration. Independent review of the installed correction remains due.

## Source change

Applied in [role-verification-cost.lua](../../../tools/tests/suites/launch-entry/cases/role-verification-cost.lua). Checked before A1628F879C757DAC8F946A1F598749EE80D43541E31B2812B2EC5873E5D51D59 and installed after 2AC894F9C3DD31A2602F76EB5566022AB181BF495521CDA42C7C86C4F0B05F28. This is a test-selector change. No production identity check was replaced.

~~~diff
-    assert(server.inputsSha256 == client.inputsSha256 and server.before.helperSha256 == client.before.helperSha256,
-        "Server and client publication inputs differ")
+    verify_publication_pair(server,client,compact_sha)
~~~

The installed predicate checks role order, valid individual digests and equality of the valid helper digest, and requires source equality for compact publication. Ordinary Server and Client inputs differ when the Client has an extra startup protocol dependency. The scoped ordinary run remains due.
