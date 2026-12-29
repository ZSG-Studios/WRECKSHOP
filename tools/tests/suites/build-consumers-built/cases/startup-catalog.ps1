$run = Invoke-Captured $program @('--catalog')
if ($run.Failure -or ($run.Output -join "`n").Trim() -cne ($inventory.Catalog -join "`n")) { 'consumers: --catalog differs' }
Test-Refusal 'an absent selector' 'unknown builtin' $program @('--catalog', 'movement-absent')
