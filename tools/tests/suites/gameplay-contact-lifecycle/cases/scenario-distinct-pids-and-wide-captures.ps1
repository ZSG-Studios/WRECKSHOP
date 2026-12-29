param([hashtable] $Inputs = @{}, [string] $CaseRoot)

# IDs deliberately differ from both the PIDs and their low 32 bits.
$wide=New-ToyContactScenarioInputs
$wideInputs=$wide.Closure.Inputs
$wideInputs.Journal=@{}+$wideInputs.Journal
$wideInputs.Journal.Header=@{}+$wideInputs.Journal.Header
$wide.Selection.HostProcess=5000000001L
$wideInputs.Binding.HostProcess=5000000001L
$wideInputs.Journal.Header.process=5000000001L
$wideInputs.Evidence.HostProcess=5000000001L
$wideInputs.Evidence.QpcOrder.Domain.HostProcess=5000000001L
$wide.Closure.Lifetime.Children.Host.Process=5000000001L
$wide.OriginalA.Process=5000000002L
$wideInputs.Evidence.OriginalLines.A.FirstOffer.Process=5000000002L
foreach ($role in 'A','B') {
    $capture=if ($role -ceq 'A') {5000000002L} else {5000000003L}
    $wideInputs.Binding.Roles[$role].Process=$capture
    $wideInputs.Clients[$role].Header.process=$capture
    $wideInputs.Evidence.OriginalLines[$role].Process=$capture
    $wide.Closure.Lifetime.Children["${role}:1"].Process=$capture
    foreach ($base in $wideInputs.Baselines) {
        if ($base.Participant -ceq "${role}:1") { $base.Process=$capture }
    }
}
$wideResult=Confirm-ToyContactScenario $wide
if ($wideResult.GuestVerdict -cne 'Missing-Daybreak' -or $wideResult.Physical.Authority.Count -ne 52 -or
    $wideResult.Physical.EvidenceRole -cne 'JoinedWindowsQpcOriginalStreams') { throw 'Wide capture correlation failed.' }
'PASS contact-scenario-distinct-PIDs-and-wide-captures'
