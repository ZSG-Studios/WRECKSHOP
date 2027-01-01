# Verification

[Overview](README.md)

2027-01-01 · No test, build or platform tool ran during this repair. The [source-name descriptor](../../../tools/tests/suites/build-target/cases/source-names.json) requires an empty findings list. The removed branch was reached only by this case. Prior G2 B12 run `98E9AC20` passed on its old inputs and supplies historical comparison only.

After exact independent review and MAIN's named release, use the approved Xmake executable from the primary Windows checkout with `ws --offline test-batch build-target/source-names`. Check the reviewed source hash and current Git-visible source set before invocation. Require one requested, observed and completed passing case, the original immutable plan, master, selection and case receipt, and native and supervisor exit zero with drained streams. Preserve the strict refusal for any unexpected name or exception count. The runtime verdict on the new bytes is pending.
