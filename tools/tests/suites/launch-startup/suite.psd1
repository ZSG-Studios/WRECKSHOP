@{
    Name = 'launch-startup'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'blank'; File = 'cases/blank.ps1' }
        @{ Id = 'catalog-list'; File = 'cases/catalog-list.ps1' }
        @{ Id = 'catalog-movement'; File = 'cases/catalog-movement.ps1' }
        @{ Id = 'catalog-elsewhere'; File = 'cases/catalog-elsewhere.ps1' }
        @{ Id = 'catalog-blank'; File = 'cases/catalog-blank.ps1' }
        @{ Id = 'no-guest-runtime'; File = 'cases/no-guest-runtime.ps1' }
        @{ Id = 'manifest-at-limit'; File = 'cases/manifest-at-limit.ps1' }
        @{ Id = 'unknown-experience'; File = 'cases/unknown-experience.ps1' }
        @{ Id = 'unknown-mode'; File = 'cases/unknown-mode.ps1' }
        @{ Id = 'empty-mode'; File = 'cases/empty-mode.ps1' }
        @{ Id = 'missing-mode'; File = 'cases/missing-mode.ps1' }
        @{ Id = 'mode-mismatch'; File = 'cases/mode-mismatch.ps1' }
        @{ Id = 'absent-addon'; File = 'cases/absent-addon.ps1' }
        @{ Id = 'undeclared-addon'; File = 'cases/undeclared-addon.ps1' }
        @{ Id = 'unused-addon'; File = 'cases/unused-addon.ps1' }
        @{ Id = 'wrong-realm'; File = 'cases/wrong-realm.ps1' }
        @{ Id = 'missing-profile'; File = 'cases/missing-profile.ps1' }
        @{ Id = 'reserved-id'; File = 'cases/reserved-id.ps1' }
        @{ Id = 'duplicate-id'; File = 'cases/duplicate-id.ps1' }
        @{ Id = 'guest-required'; File = 'cases/guest-required.ps1' }
        @{ Id = 'missing-argument'; File = 'cases/missing-argument.ps1' }
        @{ Id = 'unknown-argument'; File = 'cases/unknown-argument.ps1' }
        @{ Id = 'catalog-unknown'; File = 'cases/catalog-unknown.ps1' }
        @{ Id = 'catalog-blank-elsewhere'; File = 'cases/catalog-blank-elsewhere.ps1' }
        @{ Id = 'manifest-oversized'; File = 'cases/manifest-oversized.ps1' }
        @{ Id = 'linked-package'; File = 'cases/linked-package.ps1' }
        @{ Id = 'fallback-movement'; File = 'cases/fallback-movement.ps1' }
        @{ Id = 'leftover-process'; File = 'cases/leftover-process.ps1' }
        @{ Id = 'leftover-grandchild'; File = 'cases/leftover-grandchild.ps1' }
        @{ Id = 'guest-runtime'; File = 'cases/guest-runtime.ps1' }
        @{ Id = 'catalog-changed'; File = 'cases/catalog-changed.ps1' }
        @{ Id = 'catalog-movement-rust'; File = 'cases/catalog-movement-rust.ps1' }
        @{ Id = 'catalog-movement-c'; File = 'cases/catalog-movement-c.ps1' }
        @{ Id = 'catalog-movement-cpp'; File = 'cases/catalog-movement-cpp.ps1' }
        @{ Id = 'catalog-movement-zig'; File = 'cases/catalog-movement-zig.ps1' }
        @{ Id = 'catalog-movement-odin'; File = 'cases/catalog-movement-odin.ps1' }
        @{ Id = 'catalog-movement-c3'; File = 'cases/catalog-movement-c3.ps1' }
        @{ Id = 'catalog-movement-assemblyscript'; File = 'cases/catalog-movement-assemblyscript.ps1' }
        @{ Id = 'catalog-movement-csharp'; File = 'cases/catalog-movement-csharp.ps1' }
        @{ Id = 'catalog-movement-luau'; File = 'cases/catalog-movement-luau.ps1' }
    )
}
