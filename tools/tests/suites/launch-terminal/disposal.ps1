# Use the real child/worker cleanup with in-memory resources. No image adapter is loaded.
. "$PSScriptRoot/../../../live/session/processes.ps1"
function New-DisposalFixture([bool] $Fault = $false) {
    $item = [pscustomobject]@{ HasExited = $true; Calls = 0; Fault = $Fault }
    Add-Member -InputObject $item -MemberType ScriptMethod -Name Dispose -Value {
        $this.Calls++
        if ($this.Fault) { throw 'Synthetic disposal failure' }
    }
    $item
}
function Add-LiveContactSupervisorObservedEdge($Context, $Kind, $Child) {
    if ($Kind -ceq 'Cleanup') { $Context.cleaned.Add($Child.record.role) }
}
function Set-LiveContactSupervisorUnavailable($Context) { $Context.unavailable = $true }

# Only the public result is simulated. Even on failure the owner can have set released.
function Close-LiveProcessesAndImages($Context) {
    Close-LiveProcesses $Context
    $Context.imageVerification.released = $true
    if ($Context.imageOutcome -ceq 'fault') { 'Reviewed image lease disposal failed for client' }
    if ($Context.imageOutcome -ceq 'throw') { throw 'Synthetic finalizer failure' }
}
$ctx = @{
    children = [Collections.Generic.List[object]]::new()
    cleaned = [Collections.Generic.List[string]]::new()
    unavailable = $false
    ContactDenialStartupData = $null
    imageOutcome = 'clean'
    imageVerification = @{ released = $false }
}
foreach ($role in 'Host','A') {
    $ctx.children.Add(@{
        record = @{ role = $role; exitObservedMilliseconds = 0L; exitTimeStatus = 'observed'; exit = 0 }
        cursors = @()
        pumps = @()
        streams = @((New-DisposalFixture), (New-DisposalFixture))
        process = New-DisposalFixture
    })
}
$ctx.workers = @(@{
    process = New-DisposalFixture
    record = @{ pid = 101; exitObservedMilliseconds = 0L; exitTimeStatus = 'observed'; exit = 0 }
})
