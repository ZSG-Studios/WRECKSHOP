@{
    Name = 'launch-entry'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'xmake-native-status'; File = 'cases/xmake-native-status.ps1' }
        @{ Id = 'expired-role-start'; File = 'cases/expired-role-start.ps1' }
        @{ Id = 'role-exit-and-log-failure'; File = 'cases/role-exit-and-log-failure.ps1' }
        @{ Id = 'clean-and-crash-stop-refusals'; File = 'cases/clean-and-crash-stop-refusals.ps1' }
        @{ Id = 'launch-failure-category'; File = 'cases/launch-failure-category.ps1' }
        @{ Id = 'h11-client-input-recheck'; File = 'cases/h11-client-input-recheck.ps1' }
    )
}
