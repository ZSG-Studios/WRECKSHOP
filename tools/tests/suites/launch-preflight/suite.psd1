@{
    Name = 'launch-preflight'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'missing-executable-path'; File = 'cases/missing-executable-path.ps1' }
        @{ Id = 'missing-command-line'; File = 'cases/missing-command-line.ps1' }
        @{ Id = 'missing-path-and-command'; File = 'cases/missing-path-and-command.ps1' }
        @{ Id = 'omitted-path'; File = 'cases/omitted-path.ps1' }
        @{ Id = 'omitted-command'; File = 'cases/omitted-command.ps1' }
        @{ Id = 'inventory-failed'; File = 'cases/inventory-failed.ps1' }
        @{ Id = 'inventory-partial'; File = 'cases/inventory-partial.ps1' }
        @{ Id = 'inventory-null'; File = 'cases/inventory-null.ps1' }
        @{ Id = 'nontext-executable-path'; File = 'cases/nontext-executable-path.ps1' }
        @{ Id = 'native-prefix'; File = 'cases/native-prefix.ps1' }
        @{ Id = 'native-command'; File = 'cases/native-command.ps1' }
        @{ Id = 'project-xmake-image'; File = 'cases/project-xmake-image.ps1' }
        @{ Id = 'project-game-command'; File = 'cases/project-game-command.ps1' }
        @{ Id = 'project-worker-image'; File = 'cases/project-worker-image.ps1' }
        @{ Id = 'shell-forward'; File = 'cases/shell-forward.ps1' }
        @{ Id = 'shell-backslash'; File = 'cases/shell-backslash.ps1' }
        @{ Id = 'shell-mixed-case'; File = 'cases/shell-mixed-case.ps1' }
        @{ Id = 'conflict-then-incomplete'; File = 'cases/conflict-then-incomplete.ps1' }
        @{ Id = 'first-incomplete'; File = 'cases/first-incomplete.ps1' }
        @{ Id = 'later-conflict'; File = 'cases/later-conflict.ps1' }
        @{ Id = 'self-excluded'; File = 'cases/self-excluded.ps1' }
        @{ Id = 'name-excluded'; File = 'cases/name-excluded.ps1' }
        @{ Id = 'shell-root-only'; File = 'cases/shell-root-only.ps1' }
        @{ Id = 'shell-script-only'; File = 'cases/shell-script-only.ps1' }
        @{ Id = 'outside-native'; File = 'cases/outside-native.ps1' }
        @{ Id = 'complete-empty'; File = 'cases/complete-empty.ps1' }
        @{ Id = 'text-completion'; File = 'cases/text-completion.ps1' }
        @{ Id = 'blank-path'; File = 'cases/blank-path.ps1' }
        @{ Id = 'blank-command'; File = 'cases/blank-command.ps1' }
        @{ Id = 'nontext-command'; File = 'cases/nontext-command.ps1' }
        @{ Id = 'mistyped-self'; File = 'cases/mistyped-self.ps1' }
        @{ Id = 'omitted-map-fields'; File = 'cases/omitted-map-fields.ps1' }
        @{ Id = 'incompatible-client-image'; File = 'cases/incompatible-client-image.ps1' }
    )
}
