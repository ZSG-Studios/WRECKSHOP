# Repair

[Overview](README.md)

TI82 restored the five original Full fixture inputs on 2026-12-29. The portable migration mapped those inputs to the Full selection, data owner, authored display fixture, native settings event reader and native data scope. Four were added to the shared required-files inventory. The fifth was already present.

### Public source and patch identity

The TI82 historical inventory changed from `DB5F4E68` to `103DC587`, patch `EF61A38A`. Commit `4e7085bb` retired the original tooling paths. The portable follow-up changed [tools/tests/expected.json](../../../tools/tests/expected.json) and [the required-files control](../../../tools/tests/suites/layout/cases/required-files.lua). The independently prepared delta `524F3C16A2D8F4F1915E872BE56CEE42CB834209144267415F79C8512F00B340` was checked on preimages `B5D28A1A` and `4E22929B`. The later executed selection bound applied inventory `4DD92F7E`.

The five portable inputs are `tools/pipeline/domains/gameplay/plan/full.lua`, `tools/pipeline/domains/daybreak/full_io.lua`, `tools/pipeline/domains/gameplay/plan/display.json`, `tools/pipeline/domains/daybreak/observations.lua`, and `tools/pipeline/domains/daybreak/native/src/full_data.rs`. Four registrations were added. Native data scope was already listed. The case reads the working files and checks each exact omission in isolation. The fixing commit is **Unknown**.
