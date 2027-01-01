# Repair

[Overview](README.md)

**2026-12-30.** Workflow Tooling integrated entry source `D709B3A9`. It compares explicitly requested project and file operands with the actual resolved root and build file before public dispatch or fixture lease intake. Empty, repeated and mismatched explicit selections refuse. Implicit discovery retains its normal route.

## Source identities

- `tools/pipeline/core/entry.lua` changed from `64278147` to reviewed installed `D709B3A9`. Both public and fixture entry check the original requested project and file against the resolved root before dispatch or fixture lease intake. Relative files are resolved against an explicit project when supplied. The guard retains implicit discovery and refuses ambiguous explicit inputs.
- The `discovery/nested-checkout` selector verifies the changed boundary. The installed Xmake distribution was preserved. The exact fix commit is Unknown.
