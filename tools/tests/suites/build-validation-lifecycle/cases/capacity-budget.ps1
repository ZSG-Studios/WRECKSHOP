. "$PSScriptRoot/../fixture.ps1" -Capacity
foreach($relative in '.data/tmp/bf0/.data/build/debug','.data/tmp/validation-legacy/build/debug'){
    $legacy=Join-Path $f $relative
    [void][IO.Directory]::CreateDirectory($legacy)
    Set-Content -LiteralPath "$legacy/wreckshop.exe" 'retained synthetic engine marker'
}
Write-SlotRecord "$l/engine-output-roots.json" @{roots=@('.data/tmp/validation-legacy/build','.data/tmp/bf0/.data/build')}
$initial=@(Get-EngineBuildInventory $f $l @())
if($initial.Count -ne 3 -or @($initial | Where-Object state -CEQ retained).Count -ne 2){throw 'Legacy or primary count differs'}
$scopes=@{}
$race=@{}
foreach($label in 'final-a','final-b'){
    $scopes[$label]=Scope $label "$label-job" 'cache-only'
    $race[$label]=Start-Launcher @("--init-slot=$label",'--phase=cache-only') '' "$label-job" $scopes[$label]
}
$errors=@()
foreach($label in 'final-a','final-b'){
    try { End-Launcher $race[$label] pass }
    catch { $errors += $_.Exception.Message }
}
if($errors.Count){throw ($errors -join [Environment]::NewLine)}
End-Launcher (Start-Launcher @('early') 'final-a' 'final-a-job' $scopes['final-a']) pass
$tickets=@(Read-SlotTickets $l)
$full=@(Get-EngineBuildInventory $f $l $tickets)
if($tickets.Count -ne 2 -or $full.Count -ne 5 -or
   @($full | Where-Object root -EQ '.data/tmp/validation-final-a/build').Count -ne 1){
    throw 'Ticket and populated directory were double counted'
}
$budget=Get-SlotBudget $tickets 512
if($budget.reserve -ne 2048 -or $budget.floor -ne 512){throw 'Lost concurrent reservation'}
Assert-SlotCapacity 3584 1024 $budget.floor $budget.reserve
try {
    Assert-SlotCapacity 3583 1024 $budget.floor $budget.reserve
    throw 'Disk overcommit accepted'
} catch { if($_.Exception.Message -notlike 'Insufficient disk*'){throw} }
End-Launcher (Start-Launcher @('--recover-slot=final-a',"--scope-sha256=$($scopes['final-a'])") '' '' '') pass
$remaining=@(Read-SlotTickets $l)
if($remaining.Count -ne 1 -or $remaining[0].slot -cne 'final-b'){throw 'Recovery changed the other job'}
End-Launcher (Start-Launcher @('--last-consumer','pass') 'final-b' 'final-b-job' $scopes['final-b']) pass
if(@(Get-EngineBuildInventory $f $l @(Read-SlotTickets $l)).Count -ne 3){throw 'Unexpected retained output count'}
'PASS disjoint allocations beyond four outputs, disk boundary, ticket dedup and independent recovery'
