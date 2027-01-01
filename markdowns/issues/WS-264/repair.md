# Repair

[Overview](README.md)

## 2026-12-31 · Implementation

The website input collector was brought in line with the native snapshot's actual reads, including package and lock files, the site source tree and referenced documents. Git's retained binary listing remained a separate input to the website evidence path.

## Applied changes

Applied `tools/pipeline/domains/verification/discovery/evidence.lua` at `553C95C3`. The change reads captured Git stdout as binary on success, preserving the NUL-separated records used by `diff()`. The matching regression is `tools/tests/suites/discovery/cases/diff-unicode-name.lua`; the retained ordinary leaf is `47A1B096`. The installed collector and website call were covered by the joined native readback. Full saved collector before/after identities are Unknown in this closure record.
