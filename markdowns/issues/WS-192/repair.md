# Repair

[Overview](README.md)

Networking updated the Cargo artifact matcher to accept the exact `build/<package>/<unit>/out` layout. The executable must match the nested unit and the platform suffix. The ordinary dependency-directory layout remains accepted, and the CLI still uses a separate non-test artifact check.

### Applied source changes

- `tools/pipeline/domains/gameplay/simulation/native.lua` — Networking landed `200018069888755878E028DBD49230FA52C402FA3B6FDE0A3802EBB33B53464C` on the `6cef4912` baseline. The artifact matcher accepts `build/<package>/<unit>/out` only when the package and 16-hex unit match the filename and Cargo’s declared artifact. The original dependency-directory match remains available. Exact failing source preimage: Unknown.
- `tools/pipeline/domains/gameplay/simulation/simulator.lua` — Addons landed focused artifact-matcher controls at `7265C297A6F3DE3980CB3202F5BBD14E3B985BCBD4A2AFCC35017A72E46151F0`, bound to `tools/tests/suites/gameplay-simulator/cases/unit-identity-and-empty.json` at `56CC0E048459CAD49FEF98BDC805779F565AD4A1CAEAC4DCCE9A75552BCF75AF`. The controls exercise four allowed shapes and seven precise refusals through the shared matcher. Prior control source identity: Unknown.

The later WS-039 relocation changed the native file from `20001806` to `469E2C8C3684C28428741A88C283ECBE526BE807284D1FC60D0B50329640FC27` and retained the artifact matcher. The WS-192 receipt applies to the earlier file identity.
