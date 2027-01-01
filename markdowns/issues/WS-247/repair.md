# Repair

[Overview](README.md)

2026-12-31. The Wasm guide correction cites the recorded four SDK 35.0 guest passes. The audit guide correction sets the direct fixture memory limit to one 64 KiB page. Owners reconciled wording in the .NET header and packer, libraries, upstream and Foundry Bevy documents.

2027-01-01. Commit `128a43fb` changed the Cargo linker comment without changing flags. The comment describes the build domain that supplies the linker path.

## Applied files and references

- Commit `128a43fb52988866a4fc6db7987d3f3b9d5500a4` is the comment-only `.cargo/config.toml` repair. Git blob `7990d4a8df94b1d40600ae1c05a04433f0ac2faf` and checkout SHA-256 `D8837CE74827D071312277FBDA5E206EE37679EB5F40C0C50AD83BD2A6A13733` identify the verified result. The comment points to `tools/pipeline/domains/build`; `environment.lua` there configures Cargo from the platform linker selected in `tools/pipeline/backends/windows/build.lua`.
- `markdowns/wasm.md` after-file `43522700` records the guest passes. `markdowns/plan/audit.md` after-file `1C7D2591` corrects the fixture memory limit. The recorded reviewed after-files for `sdk/runtimes/dotnet/defer.h` and `tools/addons/dotnet/pack/src/bundle.rs` are `43E03602` and `B877690C`. The earlier documentation repairs have their original scope; standalone revisions or exact pre-edit digests for the remainder are Unknown here.
