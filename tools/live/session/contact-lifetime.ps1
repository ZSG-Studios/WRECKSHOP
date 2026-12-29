# Passive reference continuity for the selected ContactDenial interval.
# The existing owner calls these functions at the observed native boundaries.
# A separate reviewer still resolves every source reference.
function Test-ContactLifetimeText($Value) {
    $Value -is [string] -and ![string]::IsNullOrWhiteSpace($Value)
}

function Test-ContactLifetimeObject($Value) {
    $null -ne $Value -and $Value -isnot [ValueType] -and
        $Value -isnot [string] -and $Value -isnot [array]
}

function Add-ContactLifetimeReferences($Observation, $Boundary) {
    if (!(Test-ContactLifetimeText $Boundary.SourceRef) -or
        !(Test-ContactLifetimeText $Boundary.LivenessRef) -or
        !$Observation.References.Add($Boundary.SourceRef) -or
        !$Observation.References.Add($Boundary.LivenessRef)) {
        throw 'Absent or reused boundary/liveness reference.'
    }
    [pscustomobject]@{ SourceRef=$Boundary.SourceRef; LivenessRef=$Boundary.LivenessRef }
}

function Test-ContactLifetimeOwner($Observation, $Boundary) {
    $Boundary -is [Collections.IDictionary] -and
        (Test-ContactLifetimeText $Boundary.RunId) -and $Boundary.RunId -ceq $Observation.RunId -and
        $Boundary.Run -is [long] -and $Boundary.Run -eq $Observation.Run -and
        $Boundary.Session -is [long] -and $Boundary.Session -eq $Observation.Session -and
        [object]::ReferenceEquals($Observation.Supervisor, $Boundary.Supervisor) -and
        [object]::ReferenceEquals($Observation.NativeSelf, $Boundary.NativeSelf) -and
        [object]::ReferenceEquals($Observation.SessionOwner, $Boundary.SessionOwner)
}

function New-ContactDenialLifetimeObservation($Opening) {
    if ($Opening -isnot [Collections.IDictionary] -or $Opening.Mode -isnot [string] -or
        $Opening.Mode -cne 'ContactDenial') { return $null }

    $observation = @{
        Status='Open'; Reason=$null; Children=@{}
        References=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        Objects=[Collections.Generic.HashSet[object]]::new([Collections.Generic.ReferenceEqualityComparer]::Instance)
        ProcessIds=[Collections.Generic.HashSet[long]]::new()
        RunId=$Opening.RunId; Run=$Opening.Run; Session=$Opening.Session; LauncherRef=$Opening.LauncherRef
        Supervisor=$Opening.Supervisor; NativeSelf=$Opening.NativeSelf; SessionOwner=$Opening.SessionOwner
    }
    try {
        if (!(Test-ContactLifetimeText $Opening.LauncherRef) -or !(Test-ContactLifetimeText $Opening.RunId) -or
            $Opening.Run -isnot [long] -or $Opening.Run -le 0 -or
            $Opening.Session -isnot [long] -or $Opening.Session -le 0) {
            throw 'Missing original launcher or run/session identity.'
        }
        foreach ($roleObject in $Opening.Supervisor, $Opening.NativeSelf, $Opening.SessionOwner) {
            if (!(Test-ContactLifetimeObject $roleObject)) { throw 'Missing original supervisor association.' }
            [void]$observation.Objects.Add($roleObject)
        }
        # The managed self reference and native incarnation reference are different facts.
        if ([object]::ReferenceEquals($Opening.Supervisor, $Opening.NativeSelf)) {
            throw 'Unbound native supervisor incarnation.'
        }
        $observation.Opening = Add-ContactLifetimeReferences $observation $Opening
    } catch {
        $observation.Status='Unavailable'
        $observation.Reason=$_.Exception.Message
    }
    $observation
}

function Add-ContactDenialLifetimeEdge($Observation, $Edge) {
    if (!$Observation -or $Observation.Status -cne 'Open') { return }
    try {
        if (!(Test-ContactLifetimeOwner $Observation $Edge)) { throw 'Original supervisor or session differs.' }
        if ($Edge.Role -isnot [string] -or $Edge.Role -cnotin @('Host','A:1','B:1') -or
            $Edge.Kind -isnot [string] -or $Edge.ProcessId -isnot [long] -or $Edge.ProcessId -le 0) {
            throw 'Missing exact original role, boundary or capture process identity.'
        }

        $role = $Edge.Role
        $child = $Observation.Children[$role]
        if ($Edge.Kind -ceq 'Start') {
            if ($child -or !$Observation.ProcessIds.Add($Edge.ProcessId) -or
                !(Test-ContactLifetimeText $Edge.IncarnationRef) -or
                !$Observation.References.Add($Edge.IncarnationRef)) {
                throw 'Original start or incarnation is missing or reused.'
            }
            foreach ($childObject in $Edge.Process, $Edge.NativeChild) {
                if (!(Test-ContactLifetimeObject $childObject) -or !$Observation.Objects.Add($childObject)) {
                    throw 'Original native child association is missing or reused.'
                }
            }
            $Observation.Children[$role] = @{
                Next='Acquire'; Process=$Edge.Process; NativeChild=$Edge.NativeChild; ProcessId=$Edge.ProcessId
                IncarnationRef=$Edge.IncarnationRef; Start=(Add-ContactLifetimeReferences $Observation $Edge)
            }
            return
        }

        if (!$child -or $child.Next -cne $Edge.Kind -or $child.ProcessId -ne $Edge.ProcessId -or
            ![object]::ReferenceEquals($child.Process, $Edge.Process) -or
            ![object]::ReferenceEquals($child.NativeChild, $Edge.NativeChild)) {
            throw 'Original child replaced or boundary missing/out of order.'
        }
        $streams = 'StdoutSource','StdoutDestination','StderrSource','StderrDestination'
        $pumps = 'StdoutPump','StderrPump'
        if ($Edge.Kind -ceq 'Acquire') {
            if (!(Test-ContactLifetimeText $Edge.CaptureRef) -or !$Observation.References.Add($Edge.CaptureRef)) {
                throw 'Original capture association is absent or reused.'
            }
            foreach ($name in $streams) {
                if (!(Test-ContactLifetimeObject $Edge[$name]) -or !$Observation.Objects.Add($Edge[$name])) {
                    throw 'Original stream endpoint is missing or reused.'
                }
            }
            foreach ($name in $pumps) {
                if ($Edge[$name] -isnot [Threading.Tasks.Task]) { throw 'Missing original stream pump.' }
            }
            foreach ($name in ($streams + $pumps)) { $child[$name]=$Edge[$name] }
            $child.CaptureRef=$Edge.CaptureRef
        } else {
            if (!(Test-ContactLifetimeText $Edge.CaptureRef) -or $child.CaptureRef -cne $Edge.CaptureRef) {
                throw 'Original capture was replaced.'
            }
            foreach ($name in ($streams + $pumps)) {
                if (![object]::ReferenceEquals($child[$name], $Edge[$name])) {
                    throw 'Original stream or pump was replaced.'
                }
            }
        }

        switch -CaseSensitive ($Edge.Kind) {
            Acquire  { $child.Next='Terminal' }
            Terminal {
                if ($Edge.ExitCode -isnot [int]) { throw 'Original terminal outcome is missing.' }
                $child.ExitCode=$Edge.ExitCode
                $child.Next='Drain'
            }
            Drain {
                foreach ($name in $pumps) {
                    if ($child[$name].Status -ne [Threading.Tasks.TaskStatus]::RanToCompletion) {
                        throw 'Original drain did not complete successfully.'
                    }
                }
                $child.Next='Cleanup'
            }
            Cleanup { $child.Next='Closed' }
        }
        $child[$Edge.Kind]=Add-ContactLifetimeReferences $Observation $Edge
    } catch {
        $Observation.Status='Unavailable'
        $Observation.Reason=$_.Exception.Message
    }
}

function Complete-ContactDenialLifetimeObservation($Observation, $Closing) {
    if (!$Observation) { return [pscustomobject]@{ Status='Unavailable'; Reason='No selected original interval.' } }
    if ($Observation.Status -cne 'Open') {
        return [pscustomobject]@{ Status='Unavailable'; Reason=$Observation.Reason }
    }
    try {
        if (!(Test-ContactLifetimeOwner $Observation $Closing) -or
            !(Test-ContactLifetimeText $Closing.CaptureRef) -or
            !$Observation.References.Add($Closing.CaptureRef)) {
            throw 'Original live closing boundary is absent or mismatched.'
        }
        $closingRef=Add-ContactLifetimeReferences $Observation $Closing
        $children=@{}
        foreach ($role in 'Host','A:1','B:1') {
            $child=$Observation.Children[$role]
            if (!$child -or $child.Next -cne 'Closed') { throw "Original $role is not closed." }
            $projected=[ordered]@{
                Participant=$role; Process=$child.ProcessId; IncarnationRef=$child.IncarnationRef
                CaptureRef=$child.CaptureRef; ExitCode=$child.ExitCode
            }
            foreach ($kind in 'Start','Acquire','Terminal','Drain','Cleanup') {
                $projected[$kind]=[pscustomobject]@{
                    SourceRef=$child[$kind].SourceRef; LivenessRef=$child[$kind].LivenessRef
                }
            }
            $children[$role]=[pscustomobject]$projected
        }
        $Observation.Status='Closed'
        [pscustomobject]@{
            Status='ObservedInterval'; RunId=$Observation.RunId; Run=$Observation.Run; Session=$Observation.Session
            LauncherRef=$Observation.LauncherRef; CaptureRef=$Closing.CaptureRef
            Opening=[pscustomobject]@{SourceRef=$Observation.Opening.SourceRef; LivenessRef=$Observation.Opening.LivenessRef}
            Children=$children; Closing=$closingRef
        }
    } catch {
        $Observation.Status='Unavailable'
        $Observation.Reason=$_.Exception.Message
        [pscustomobject]@{ Status='Unavailable'; Reason=$Observation.Reason }
    }
}
