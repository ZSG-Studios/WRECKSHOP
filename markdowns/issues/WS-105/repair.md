# Repair

[Overview](README.md)

The scoped change separated the dedicated role's direct JSON dependency from the default-client dependency graph. The exact owning patch and original intake wording are **Unknown**.

### Public source and patch identity

The public manifest to inspect is [game/Cargo.toml](../../../game/Cargo.toml). The retained applied-state evidence for the historical correction is dependency graph `FD4FC226980EA8F41A7D882B685572AB776B5A1E0EB920FB7E27C0D597AB4BE8`, compared against the DEP16 client baseline. It isolates the verified direct dependency change to the dedicated role on those inputs. The original manifest preimage, postimage, patch and fixing revision are **Unknown**.

The manifest in the later working checkout based on main `f3245c0151c834cd24377821fd1f4778126f0954` has an optional `serde_json = "=1.0.157"` dependency enabled by both the client and server features. That later wiring has a different graph scope. No graph result is inferred from this source read.
