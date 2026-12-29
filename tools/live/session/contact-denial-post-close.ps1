# A public handoff after original closure. Original review owners resolve
# custody and supply both distinct reviews before this comparison.
function Complete-LiveContactDenialPostClose {
    param($Context, $Binding, $Early, $ClosedPublic, $Lifetime, $ReviewedInterval, $ScopeObservation, $AReadback, $BReadback)

    if ($ClosedPublic -isnot [Collections.IDictionary] -or $ClosedPublic.Count -ne 6 -or
        $ClosedPublic.Inputs -isnot [Collections.IDictionary] -or
        !(Test-ContactDenialScalarText $ClosedPublic.CaptureRef)) {
        throw 'Original closed gameplay projection unavailable.'
    }
    foreach ($key in 'Header','SlotFacts','Registrations','Clients','Inputs','CaptureRef') {
        if ($key -cnotin $ClosedPublic.Keys) { throw "Original closed gameplay projection missing $key." }
    }
    if ($Lifetime -isnot [Collections.IDictionary] -or $ReviewedInterval -isnot [Collections.IDictionary] -or
        $Lifetime.Children -isnot [Collections.IDictionary] -or $ReviewedInterval.Children -isnot [Collections.IDictionary]) {
        throw 'Independent original launcher lifetime and reviewed supervisor interval required.'
    }
    foreach ($field in 'RunId','ReviewRef','LauncherRef','CaptureRef') {
        if (!(Test-ContactDenialScalarText $Lifetime[$field]) -or !(Test-ContactDenialScalarText $ReviewedInterval[$field]) -or
            $Lifetime[$field] -cne $ReviewedInterval[$field]) { throw "Original lifetime and interval differ: $field." }
    }
    foreach ($field in 'Run','Session') {
        if ($Lifetime[$field] -isnot [long] -or $ReviewedInterval[$field] -isnot [long] -or
            $Lifetime[$field] -ne $ReviewedInterval[$field]) { throw "Original lifetime and interval differ: $field." }
    }
    if ($Lifetime.CaptureRef -cne $ClosedPublic.CaptureRef) { throw 'Original lifetime belongs to a different closure.' }
    foreach ($role in 'Host','A:1','B:1') {
        $child=$Lifetime.Children[$role]
        $edge=$ReviewedInterval.Children[$role]
        if ($child -isnot [Collections.IDictionary] -or $edge -isnot [Collections.IDictionary] -or
            $child.Process -isnot [long] -or $edge.Process -isnot [long] -or $child.Process -ne $edge.Process) {
            throw "Original lifetime and interval child differs: $role."
        }
        foreach ($field in 'Participant','IncarnationRef','CaptureRef','StartRef','TerminalRef','DrainRef') {
            if (!(Test-ContactDenialScalarText $child[$field]) -or !(Test-ContactDenialScalarText $edge[$field]) -or
                $child[$field] -cne $edge[$field]) { throw "Original lifetime and interval child differs: $role $field." }
        }
    }

    $domain=$ClosedPublic.Inputs.Evidence.QpcOrder.Domain
    $scope=Confirm-EV77WindowsScope -Lifetime $ReviewedInterval -Scope $ScopeObservation -Domain $domain
    $closed=@{
        Header=$ClosedPublic.Header; SlotFacts=$ClosedPublic.SlotFacts
        Registrations=$ClosedPublic.Registrations; Clients=$ClosedPublic.Clients
        Evidence=@{CaptureRef=$ClosedPublic.CaptureRef; Inputs=$ClosedPublic.Inputs; Lifetime=$Lifetime; SharedScope=$scope}
    }
    Complete-LiveContactDenialPublicReadbacks $Context $Binding $Early $closed $AReadback $BReadback
}
