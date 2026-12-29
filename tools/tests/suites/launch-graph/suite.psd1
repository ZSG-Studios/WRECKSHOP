@{
    Name = 'launch-graph'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'graphs-and-type-only-origins'; File = 'cases/graphs-and-type-only-origins.ps1' }
        @{ Id = 'proc-macro-rows-and-origins'; File = 'cases/proc-macro-rows-and-origins.ps1' }
        @{ Id = 'proc-macro-malformed-row'; File = 'cases/proc-macro-malformed-row.ps1' }
        @{ Id = 'proc-macro-vendored-origin-refused'; File = 'cases/proc-macro-vendored-origin-refused.ps1' }
        @{ Id = 'empty-graph'; File = 'cases/empty-graph.ps1' }
        @{ Id = 'truncated-depth'; File = 'cases/truncated-depth.ps1' }
        @{ Id = 'forbidden-closure'; File = 'cases/forbidden-closure.ps1' }
        @{ Id = 'client-control-missing'; File = 'cases/client-control-missing.ps1' }
        @{ Id = 'registry-bevy-refused'; File = 'cases/registry-bevy-refused.ps1' }
        @{ Id = 'opposite-role-refused'; File = 'cases/opposite-role-refused.ps1' }
        @{ Id = 'missing-protocol-feature'; File = 'cases/missing-protocol-feature.ps1' }
        @{ Id = 'protocol-match'; File = 'cases/protocol-match.ps1' }
        @{ Id = 'protocol-mismatch'; File = 'cases/protocol-mismatch.ps1' }
        @{ Id = 'protocol-missing'; File = 'cases/protocol-missing.ps1' }
    )
}
