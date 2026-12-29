@{
    Name = 'layout'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'required-files'; File = 'cases/required-files.ps1' }
        @{ Id = 'registered-sources'; File = 'cases/registered-sources.ps1' }
        @{ Id = 'retired-tool-paths'; File = 'cases/retired-tool-paths.ps1' }
        @{ Id = 'checkout-inventory'; File = 'cases/checkout-inventory.ps1' }
        @{ Id = 'platform-entry-points'; File = 'cases/platform-entry-points.ps1' }
        @{ Id = 'role-features'; File = 'cases/role-features.ps1' }
        @{ Id = 'rust-test-inventory'; File = 'cases/rust-test-inventory.ps1' }
        @{ Id = 'xmake-menus'; File = 'cases/xmake-menus.ps1' }
        @{ Id = 'live-route-inputs'; File = 'cases/live-route-inputs.ps1' }
        @{ Id = 'live-dispatch-targets'; File = 'cases/live-dispatch-targets.ps1' }
        @{ Id = 'pin-routes'; File = 'cases/pin-routes.ps1' }
        @{ Id = 'session-modes'; File = 'cases/session-modes.ps1' }
        @{ Id = 'incompatible-protocol'; File = 'cases/incompatible-protocol.ps1' }
        @{ Id = 'addon-toolchain'; File = 'cases/addon-toolchain.ps1' }
        @{ Id = 'language-catalog'; File = 'cases/language-catalog.ps1' }
        @{ Id = 'fixture-sdk-links'; File = 'cases/fixture-sdk-links.ps1' }
    )
}
