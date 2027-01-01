-- Source and installed inventories stay independently countable after registration.
local groups = {
    ["source-names"] = "source",
    ["result-names-gnu"] = "source",
    ["result-code-names-gnu"] = "source",
    ["plan-names-gnu"] = "source",
    ["rust-starts-listed"] = "source",
    ["rust-start-planted"] = "source",
    ["version-refused-toolchain"] = "tools",
    ["gnu-linker-table"] = "source",
    ["linker-arguments"] = "source",
    ["linker-no-stack"] = "source",
    ["linker-other-stack"] = "source",
    ["linker-reads-environment"] = "source",
    ["linker-flags-commented"] = "source",
    ["gnu-pin"] = "source",
    ["gnu-variable"] = "source",
    ["unused-exception"] = "source",
    ["leftover-install"] = "source",
    ["gnu-graph"] = "source",
    ["record-intact"] = "tools",
    ["record-other-pins"] = "tools",
    ["record-missing-folder"] = "tools",
    ["record-changed-byte"] = "tools",
    ["record-deleted-file"] = "tools",
    ["record-extra-script"] = "tools",
    ["record-extra-metadata"] = "tools",
    ["record-hidden-file"] = "tools",
    ["record-link"] = "tools",
    ["install-replaces-unrecorded"] = "tools",
    ["install-keeps-old-on-failure"] = "tools",
    ["inherited-settings"] = "cargo",
    ["cargo-config-worktree"] = "cargo",
    ["cargo-config-edited"] = "cargo",
    ["cargo-config-uncommitted"] = "cargo",
    ["cargo-config-above"] = "cargo",
    ["cargo-config-home"] = "cargo",
    ["cargo-config-own"] = "cargo",
    ["cargo-config-clone"] = "cargo",
    ["cargo-config-stops-cargo"] = "cargo",
    ["notices-starts-cargo-guarded"] = "cargo",
    ["cargo-config-argument"] = "cargo",
    ["cargo-arguments-unchanged"] = "cargo",
    ["cargo-rest-of-line"] = "cargo",
    ["planted-git"] = "cargo",
    ["planted-git-by-name"] = "cargo",
    ["git-missing"] = "cargo",
    ["engine-names-no-commit"] = "cargo",
    ["git-in-shared-folder"] = "cargo",
    ["compile-recorded"] = "tools",
    ["compile-unrecorded"] = "tools",
    ["compile-other-pins"] = "tools",
    ["compile-changed-compiler"] = "tools",
    ["compile-linked-toolchain"] = "tools",
    ["compile-changed-wrapper"] = "tools",
    ["compile-guest-unrecorded"] = "tools",
    ["compile-changed-linker"] = "tools",
    ["compile-linked-linker"] = "tools",
    ["module-replaced"] = "cargo",
    ["archive-outside-settings"] = "cargo",
    ["csharp-outside-files"] = "cargo",
    ["program-intact"] = "image",
    ["program-no-high-entropy"] = "image",
    ["program-no-randomization"] = "image",
    ["program-no-execute-lost"] = "image",
    ["program-other-stack"] = "image",
    ["program-gnu-runtime"] = "image",
    ["program-stale-gnu-build"] = "image",
    ["program-own-library"] = "image",
    ["program-missing-steam"] = "image",
    ["program-libraries-beside"] = "image",
    ["program-unknown-library"] = "image",
    ["program-windows-name-beside"] = "image",
    ["program-unusable-library"] = "image",
    ["program-imports-outside-file"] = "image",
    ["program-imports-without-size"] = "image",
    ["program-imports-high-address"] = "image",
    ["program-library-replaced"] = "image",
    ["program-library-overwritten"] = "image",
    ["program-library-not-marked"] = "image",
    ["program-library-planted"] = "image",
    ["program-library-api-set"] = "image",
    ["program-library-unimported"] = "image",
    ["program-local-folder"] = "image",
    ["program-microsoft-runtime"] = "image",
    ["installed-files"] = "tools", -- installed cases begin here
    ["installed-names"] = "source",
    ["compiler-host"] = "source",
    ["graph"] = "source",
    ["graph-steam"] = "source",
    ["program-host"] = "image",
    ["program-worker"] = "image",
}

function run(ctx)
    local suite = import("tools.pipeline.domains.build.suite", {rootdir = ctx.root, anonymous = true})
    assert(ctx.offline and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
           "target checks need the primary offline workspace")
    local backend = import("build",{rootdir=path.join(ctx.root,"tools/pipeline/backends",ctx.host),anonymous=true})
    for key, value in pairs(ctx.inputs) do
        assert((key == "Offline" and value == true) or (key ~= "Git" and backend.platform_input(key,value)),
               "unexpected suite input " .. key)
    end
    assert(#ctx.cases == (ctx.scope == "suite" and 91 or 1), "expected 84 source and 7 installed target cases")
    local modules = {}
    return suite.run(ctx, function(current, row, spec, case_dir)
        if row.id == "compact-publication-binding" then
            assert(spec.schema == 1 and spec.id == row.id and spec.family == "compact-publication" and
                   row.native_source == "tools/tests/suites/build-target/cases/compact-publication-binding.lua",
                   "Wrong compact publication fixture")
            return import("cases.compact-publication-binding", {rootdir=current.suite_dir, anonymous=true})
                .check(current, case_dir)
        end
        local family = groups[row.id]
        assert(family and spec.schema == 1 and spec.id == row.id and spec.family == family, "wrong target case specification")
        if not modules[family] then
            modules[family] = import("tools.pipeline.domains.build.target_" .. family, {rootdir = current.root, anonymous = true})
        end
        return modules[family].check(current, row, spec, case_dir)
    end)
end
