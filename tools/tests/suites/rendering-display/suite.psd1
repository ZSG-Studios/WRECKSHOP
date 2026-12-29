@{
    Name = 'rendering-display'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id='readiness-complete'; File='cases/readiness-complete.ps1' }
        @{ Id='readiness-partial-publication'; File='cases/readiness-partial-publication.ps1' }
        @{ Id='readiness-delayed-admission'; File='cases/readiness-delayed-admission.ps1' }
        @{ Id='readiness-missing-admission'; File='cases/readiness-missing-admission.ps1' }
        @{ Id='readiness-watchdog'; File='cases/readiness-watchdog.ps1' }
        @{ Id='readiness-wake-cutoff'; File='cases/readiness-wake-cutoff.ps1' }
        @{ Id='readiness-read-overrun'; File='cases/readiness-read-overrun.ps1' }
        @{ Id='readiness-malformed-row'; File='cases/readiness-malformed-row.ps1' }
        @{ Id='readiness-contradictory-publication'; File='cases/readiness-contradictory-publication.ps1' }
        @{ Id='readiness-duplicate-publication'; File='cases/readiness-duplicate-publication.ps1' }
        @{ Id='readiness-conflicting-publications'; File='cases/readiness-conflicting-publications.ps1' }
        @{ Id='readiness-replaced-original'; File='cases/readiness-replaced-original.ps1' }
        @{ Id='readiness-wrong-mode'; File='cases/readiness-wrong-mode.ps1' }
        @{ Id='retry-regressing-clock'; File='cases/retry-regressing-clock.ps1' }
        @{ Id='retry-changed-a'; File='cases/retry-changed-a.ps1' }
        @{ Id='marker-order'; File='cases/marker-order.ps1' }
        @{ Id='publication-order'; File='cases/publication-order.ps1' }
        @{ Id='native-result-array'; File='cases/native-result-array.ps1' }
        @{ Id='verdict-status-array'; File='cases/verdict-status-array.ps1' }
        @{ Id='accepted-run-number'; File='cases/accepted-run-number.ps1' }
        @{ Id='accepted-session-array'; File='cases/accepted-session-array.ps1' }
        @{ Id='verdict-kind-array'; File='cases/verdict-kind-array.ps1' }
        @{ Id='verdict-digest-array'; File='cases/verdict-digest-array.ps1' }
        @{ Id='authority-kind-array'; File='cases/authority-kind-array.ps1' }
        @{ Id='incomplete-ticks-text'; File='cases/incomplete-ticks-text.ps1' }
        @{ Id='worker-drops-array'; File='cases/worker-drops-array.ps1' }
        @{ Id='standalone-clock'; File='cases/standalone-clock.ps1' }
        @{ Id='closed-split-binding'; File='cases/closed-split-binding.ps1' }
    )
}
