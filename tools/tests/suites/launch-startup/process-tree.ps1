# Always release the job handle, including when stopping the job fails.
function Invoke-StartupTreeObservation($Tree, [scriptblock] $Observe) {
    $primary = $null
    $cleanup = @()
    try {
        $outcome = & $Observe
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $primary = $_
    } finally {
        try { $Tree.Stop() } catch { $cleanup += 'startup job stop failed' }
        try { $Tree.Dispose() } catch { $cleanup += 'startup job disposal failed' }
    }
    if ($cleanup.Count) {
        $first = if ($primary) { $primary.Exception.Message } else { "startup exit $($outcome.ExitCode)" }
        throw ((@($first) + $cleanup) -join '; ')
    }
    if ($primary) { throw $primary }
    $outcome
}
