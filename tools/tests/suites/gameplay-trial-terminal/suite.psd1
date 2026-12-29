@{
    Name='gameplay-trial-terminal'
    Coordinator='run.ps1'
    Cases=@(
        @{ Id='zero-ordered-at-finish'; File='cases/zero-ordered-at-finish.ps1' }
        @{ Id='zero-premature-at-finish'; File='cases/zero-premature-at-finish.ps1' }
        @{ Id='zero-string-commit-sequence-at-finish'; File='cases/zero-string-commit-sequence-at-finish.ps1' }
        @{ Id='zero-duplicate-commit-at-finish'; File='cases/zero-duplicate-commit-at-finish.ps1' }
        @{ Id='zero-missing-commit-at-finish'; File='cases/zero-missing-commit-at-finish.ps1' }
        @{ Id='impaired-ordered-at-finish'; File='cases/impaired-ordered-at-finish.ps1' }
        @{ Id='impaired-premature-at-finish'; File='cases/impaired-premature-at-finish.ps1' }
        @{ Id='impaired-string-commit-sequence-at-finish'; File='cases/impaired-string-commit-sequence-at-finish.ps1' }
        @{ Id='impaired-duplicate-commit-at-finish'; File='cases/impaired-duplicate-commit-at-finish.ps1' }
        @{ Id='impaired-missing-commit-at-finish'; File='cases/impaired-missing-commit-at-finish.ps1' }
        @{ Id='impaired-terminal-true-order'; File='cases/impaired-terminal-true-order.ps1' }
        @{ Id='impaired-terminal-duplicate'; File='cases/impaired-terminal-duplicate.ps1' }
        @{ Id='impaired-terminal-absent'; File='cases/impaired-terminal-absent.ps1' }
        @{ Id='impaired-terminal-wrong-release'; File='cases/impaired-terminal-wrong-release.ps1' }
        @{ Id='impaired-terminal-missing-own-collect'; File='cases/impaired-terminal-missing-own-collect.ps1' }
    )
}
