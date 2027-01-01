# Repair

[Overview](README.md)

## 2027-01-01 · Implementation

The fixture now sequences Host ready, passive A start and A first baseline before B starts. Its exit companion stops A after B's clean-stop stage and before Host, preserving the intended skipped-presentation refusal.

## Applied changes

Applied `tools/pipeline/domains/launch/role_checks.lua` (`4EAEE704` → `97EDB990`) and `tools/pipeline/domains/launch/role_exit_checks.lua` (`A7B09F8B` → `19FDDF71`). The first fixture adds passive A startup and its baseline before B. The exit fixture uses the same prefix and adds A's clean stop before Host. The two edits comprise five inserted lines and were read back after installation.
