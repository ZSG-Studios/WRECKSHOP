@{
    Name = 'launch-pins'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'source-rows'; File = 'cases/source-rows.ps1' }
        @{ Id = 'incomplete-status'; File = 'cases/incomplete-status.ps1' }
        @{ Id = 'deleted-source'; File = 'cases/deleted-source.ps1' }
        @{ Id = 'missing-source'; File = 'cases/missing-source.ps1' }
        @{ Id = 'reviewed-source'; File = 'cases/reviewed-source.ps1' }
        @{ Id = 'changed-source'; File = 'cases/changed-source.ps1' }
        @{ Id = 'complete-stage'; File = 'cases/complete-stage.ps1' }
        @{ Id = 'stock-identity'; File = 'cases/stock-identity.ps1' }
        @{ Id = 'changed-tick-rate'; File = 'cases/changed-tick-rate.ps1' }
        @{ Id = 'diagnostic-identity'; File = 'cases/diagnostic-identity.ps1' }
        @{ Id = 'diagnostic-requires-stage'; File = 'cases/diagnostic-requires-stage.ps1' }
        @{ Id = 'unsupported-schema'; File = 'cases/unsupported-schema.ps1' }
        @{ Id = 'public-schema-refused'; File = 'cases/public-schema-refused.ps1' }
        @{ Id = 'changed-staged-byte'; File = 'cases/changed-staged-byte.ps1' }
        @{ Id = 'raw-definition-bytes'; File = 'cases/raw-definition-bytes.ps1' }
        @{ Id = 'pin-data-roundtrip'; File = 'cases/pin-data-roundtrip.ps1' }
        @{ Id = 'changed-client'; File = 'cases/changed-client.ps1' }
        @{ Id = 'changed-module'; File = 'cases/changed-module.ps1' }
        @{ Id = 'unexpected-stage-entry'; File = 'cases/unexpected-stage-entry.ps1' }
    )
}
