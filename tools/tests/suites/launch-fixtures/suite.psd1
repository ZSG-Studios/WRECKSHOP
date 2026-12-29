@{
    Name = 'launch-fixtures'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'graph-row-order'; File = 'cases/graph-row-order.ps1' }
        @{ Id = 'compare-row-order'; File = 'cases/compare-row-order.ps1' }
        @{ Id = 'observations-and-projection-rows'; File = 'cases/observations-and-projection-rows.ps1' }
        @{ Id = 'trace-verdicts'; File = 'cases/trace-verdicts.ps1' }
        @{ Id = 'performance-and-h11-rows'; File = 'cases/performance-and-h11-rows.ps1' }
        @{ Id = 'impairment-row-order'; File = 'cases/impairment-row-order.ps1' }
        @{ Id = 'pins-run-summary'; File = 'cases/pins-run-summary.ps1' }
        @{ Id = 'rejoin-plans-and-receipts'; File = 'cases/rejoin-plans-and-receipts.ps1' }
    )
}
