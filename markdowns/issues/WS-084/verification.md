# Verification

[Overview](README.md)

2027-01-01 — D29 passed 11/11 at `09248338192A07C735DD6F06A179AFAE3E769CAB2ABFD0241B2C709C9597DBA3`. Full case binding `CFF7220E` and viewer refusal `C820E7E0` are fixture credit. The credited closed FullDisplay original is still required.

## Independent transition control

2027-01-01 — The retained Windows `gameplay-d29/full-display-case-binding` leaf `6345026E` passed. Its inputs match `full_cases.lua` `598A9BD2`, `viewer.lua` `7C0ED777` and `normalize.lua` `3ED68B05`. The case independently changes the body of the wake and application commits, verifies both refusals, restores the original body and verifies acceptance. This covers the RP51 wrong-body failure at the transition comparator. FullDisplay acceptance (row 5) still needs the original typed Host observations, independent viewer input and same-run authority and recipient comparison. The row 3 diagnostic carries separate scope.
