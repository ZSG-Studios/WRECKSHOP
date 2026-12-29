param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$c=New-ToyContactCaller
$early=Get-LiveContactDenialCallerPassiveB $c.Plan $c.Prefix
$result=Complete-LiveContactDenialCaller $c.Plan $early $c.Closed $c.F.Closure.A $c.F.Closure.B
$offerLines=[Text.Encoding]::ASCII.GetString($c.Plan.ClientA.Script.Bytes).TrimEnd([char]10).Split([char]10)
if ($offerLines.Length -ne 12 -or $early.ClientB.Participant -cne 'B:1' -or $null -ne $early.ClientB.Script -or
    $result.Physical.Authority.Count -ne 52 -or $result.GuestVerdict -cne 'Missing-Daybreak') {
    throw 'Contact caller changed the authored script, passive request or closed verdict.'
}
'PASS encounter-caller-authored-A-passive-B-and-closed-original-readbacks'
