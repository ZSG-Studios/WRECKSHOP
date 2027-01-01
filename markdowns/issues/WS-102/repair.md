# Repair

[Overview](README.md)

## 2027-01-01

The reviewed continuation needs to retain the original session-side application event through drain, with the same deadline and single submission tied to B:1. The checked consumer tools/pipeline/domains/gameplay/plan/full.lua (SHA-256 094077A5A7D89B313B14195753520E264BABA655A10A123FE4CF29B698BC4C7B) asserts exactly one original application and matches its sequence. The current producer and reader files are installed. The exact historical candidate preimage remains Unknown.

### Installed request and after-drain return

`tools/pipeline/domains/daybreak/full.lua` at 06FA886E08E74660E3C9A12D2F8BFA2EB2D2B61B80D4C7CC93586DCF72F315B5 writes and pins `full-request-source.json`, submits the exact bytes, and collects the actual Host return after closure into `full-native-return.json`. It checks the request and scenario hashes, original B admission and anchor source sequences, and acceptance before the first scheduled trigger. `tools/pipeline/domains/daybreak/launch.lua` at B164FDFEEDCB2AEB44A9197D4644254ACB930D033EEF2FA6CDC83662B472A592 connects the FullDisplay closure to that result. The installed consumer `tools/pipeline/domains/gameplay/session/viewer_application.lua` at 1C3D0072974AADE42789A741BEB45C2E0B9FD25784B94623B7530B43080E82BA verifies the original two files and projects the matching authority-journal event. Preserve the one-submit and before-first-wake obligations at the actual native boundary.
