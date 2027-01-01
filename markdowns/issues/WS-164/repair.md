# Repair

[Overview](README.md)

A root reached by the directory walk has no further parent. The three guards stop before operating on a missing parent and retain the existing checks for ordinary ancestor directories. The original setup failure occurred before any package or product was built.

## Applied sources

The three reviewed termination guards are in [files.lua](../../../tools/pipeline/domains/build/files.lua), [installation.lua](../../../tools/pipeline/domains/build/installation.lua) and [cargo.lua](../../../tools/pipeline/domains/build/cargo.lua). The Cargo-side guard was independently checked on revision `dc614455bdc12e570435d7dcdf7cae00e59bc410`. It short-circuits a missing parent before the length comparison and preserves validation of the configuration at the current directory, including the drive root. The setup-side guard file identities and exact standalone before/after digests are Unknown. The ordinary setup revalidated their behavior in the released Windows input view.
