#Requires -Version 7.2
. "$PSScriptRoot/plan.ps1"

function New-LiveRejoinPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Registry,
        [Parameter(Mandatory)][string]$ProofId,
        [Parameter(Mandatory)][ValidateRange(1,[long]::MaxValue)][long]$AnchorTick,
        [Parameter(Mandatory)][string]$ScratchDirectory
    )
    if ($Registry.Variants.Keys -cnotcontains $ProofId -or $Registry.TimeoutSeconds -ne 10) {
        throw 'Unknown rejoin proof or unexpected timeout configuration'
    }
    $variant = $Registry.Variants[$ProofId]
    $scratch = [IO.Path]::GetFullPath($ScratchDirectory)
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process') -or
        $env:WRECKSHOP_FIXTURE_TASK -or $env:WRECKSHOP_FIXTURE_RUN) {
        . "$PSScriptRoot/../../tests/multiplayer/fixture-slot.ps1"
        $testing = Get-FixturePlannerRoot $scratch
    } else {
        $testing = [IO.Path]::GetFullPath("$PSScriptRoot/../../../.data/testing")
    }
    if (!$scratch.StartsWith($testing + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Rejoin scratch must be under .data/testing'
    }
    for ($directory = [IO.DirectoryInfo]::new($scratch); $directory; $directory = $directory.Parent) {
        $item = Get-Item -LiteralPath $directory.FullName -Force -ErrorAction Stop
        if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Rejoin scratch ancestor is not an ordinary directory: $($directory.FullName)"
        }
    }
    $inputs = @{}
    foreach ($role in 'BOriginal','BReplacement') {
        $inputs[$role] = @(Get-LiveRejoinVariantInput $Registry $ProofId $role $AnchorTick)
        if (!$inputs[$role].Count) { throw "Missing $role rejoin inputs" }
    }

    $steps = foreach ($source in $variant.Steps) {
        $step = $source.Clone()
        foreach ($field in 'Tick','By','Before') {
            if (!$source.ContainsKey($field)) { continue }
            $targetField = @{Tick='Tick'; By='ByTick'; Before='BeforeTick'}[$field]
            $step[$targetField] = Get-LiveScenarioTick $AnchorTick $source[$field]
            if ($field -cne $targetField) { $step.Remove($field) }
        }
        if ($source.Action -ceq 'Wait') {
            $step.Kind = switch -CaseSensitive ($source.Signal) {
                'host-ready' { 'HostReady' }
                'replacement-first-baseline' { 'FirstBaseline' }
                'replacement-retired-old-peer-before-timeout' { 'ReplacementInsideTimeout' }
                'overlap-retired-old-generation' { 'ConcurrentReplacement' }
                default { 'ConfirmedTick' }
            }
        }
        $step
    }

    $inputDirectory = Join-Path $scratch $ProofId
    $null = New-Item -ItemType Directory -Path $inputDirectory -ErrorAction Stop
    foreach ($step in $steps | Where-Object Action -CEQ Start) {
        if (!$inputs.ContainsKey($step.Role)) { continue }
        $path = Join-Path $inputDirectory "$($step.Role).txt"
        $bytes = [Text.Encoding]::ASCII.GetBytes(($inputs[$step.Role] -join [char]10) + [char]10)
        $file = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        try { $file.Write($bytes,0,$bytes.Length) } finally { $file.Dispose() }
        $step.Script = $path
        $step.ScriptSha256 = (Get-FileHash -LiteralPath $path).Hash
    }
    @{ProofId=$ProofId; AnchorTick=$AnchorTick; TimeoutSeconds=$Registry.TimeoutSeconds; Steps=@($steps)}
}

function Invoke-LiveRejoinPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Plan,
        [Parameter(Mandatory)]$Context,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Lifecycle
    )
    foreach ($name in 'Start','Wait','Stop') {
        if ($Lifecycle[$name] -isnot [scriptblock]) { throw "Missing peer lifecycle callback: $name" }
    }
    if ($Plan.ProofId -cnotin @('crash-rejoin-inside-timeout','concurrent-same-player') -or !$Plan.Steps -or
        $Plan.TimeoutSeconds -ne 10) { throw 'Invalid rejoin plan' }
    # Wait returns the actual matched observation, never a Boolean or an expected row.
    function Wait-RejoinStep($step) {
        $observed = @(& $Lifecycle.Wait $Context $step)
        if ($observed.Count -ne 1 -or $observed[0].Signal -cne $step.Signal -or !$observed[0].EvidenceId) {
            throw "Missing observed rejoin barrier: $($step.Signal)"
        }
        $observed[0]
    }
    foreach ($step in $Plan.Steps) {
        switch -CaseSensitive ($step.Action) {
            'Start' {
                if ($step.After) {
                    $null = Wait-RejoinStep @{Role='BOriginal'; Kind='Lifecycle'; Signal=$step.After}
                }
                if ($step.Script -and (Get-FileHash -LiteralPath $step.Script).Hash -cne $step.ScriptSha256) {
                    throw "Changed rejoin input: $($step.Role)"
                }
                $null = & $Lifecycle.Start $Context $step
            }
            'Wait' { $null = Wait-RejoinStep $step }
            'Stop' {
                $stop = $step.Clone()
                if ($step.Mode -ceq 'CleanIfRunning') {
                    $state = Wait-RejoinStep @{Role=$step.Role; Kind='Lifecycle'; Signal='original-stop-state'}
                    if ($state.State -ceq 'Exited') { continue }
                    if ($state.State -cne 'Running') { throw 'Unknown original process state' }
                    $stop.Mode = 'Clean'
                }
                $null = & $Lifecycle.Stop $Context $stop
            }
            default { throw "Unknown rejoin action: $($step.Action)" }
        }
    }
}

# This verifier consumes observed process order and host timestamps from separate,
# complete streams. The caller binds opaque process identities to those streams.
function Assert-LiveRejoinEvidence {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Registry,
        [Parameter(Mandatory)][string]$ProofId,
        [Parameter(Mandatory)]$Evidence
    )
    if ($Registry.TimeoutSeconds -ne 10 -or $Registry.Variants.Keys -cnotcontains $ProofId -or $Evidence.ProofId -cne $ProofId -or
        !$Evidence.RunId -or !$Evidence.HostProcess -or $null -eq $Evidence.DroppedRecords -or $Evidence.DroppedRecords -ne 0 -or
        ($Evidence.AnchorTick -isnot [long] -and $Evidence.AnchorTick -isnot [int]) -or $Evidence.AnchorTick -le 0) {
        throw 'Wrong or incomplete rejoin evidence envelope'
    }
    $expected = $Registry.Variants[$ProofId].Expected
    $order = $Evidence.Lifecycle
    $hostProof = $Evidence.Host
    $old = $hostProof.Original
    $new = $hostProof.Replacement
    $retire = $hostProof.Retirement
    $baseline = $hostProof.Baseline
    $window = $Evidence.Motion
    $anchor = $Evidence.AnchorTick
    if ($null -eq $order.OriginalStartOrder -or $null -eq $order.OriginalExitOrder -or
        $null -eq $order.ReplacementStartOrder -or $null -eq $order.ReplacementAttemptOrder -or
        $order.ReplacementAttemptOrder -lt $order.ReplacementStartOrder -or $order.OriginalStartOrder -le 0 -or
        $order.OriginalStartOrder -ge $order.OriginalExitOrder -or $order.OriginalStartOrder -ge $order.ReplacementStartOrder -or
        $order.OriginalExitOrder -eq $order.ReplacementStartOrder -or
        !$old.Process -or !$new.Process -or $old.Process -ceq $new.Process -or
        $old.Process -ceq $Evidence.HostProcess -or $new.Process -ceq $Evidence.HostProcess -or
        $old.Process -cne $order.OriginalProcess -or $new.Process -cne $order.ReplacementProcess) {
        throw 'Missing distinct observed process order'
    }
    if (!$old.Player -or $old.Player -cne $new.Player -or $old.Generation -le 0 -or $new.Generation -le $old.Generation -or
        !$old.Body -or $old.OwnerGeneration -ne $old.Generation -or
        $old.Tick -ne (Get-LiveScenarioTick $anchor 94) -or
        $old.Xmm -ne $expected.OriginalXmm -or $old.Hits -ne $expected.OriginalHits) {
        throw 'Original holding state or replacement generation differs'
    }

    if ($old.HostProcess -cne $Evidence.HostProcess -or $retire.HostProcess -cne $Evidence.HostProcess -or
        $new.HostProcess -cne $Evidence.HostProcess -or
        $baseline.HostProcess -cne $Evidence.HostProcess -or $retire.Reason -cne 'replaced' -or
        $retire.Sequence -le 0 -or $retire.Generation -ne $old.Generation -or
        $retire.Sequence -ge $new.Sequence -or $new.Sequence -ge $baseline.Sequence -or
        $retire.ElapsedNs -le 0 -or $new.ElapsedNs -lt $retire.ElapsedNs) {
        throw 'Missing replacement retirement before timeout'
    }
    $native = $Evidence.NativeExpiry
    $binding = $native.Binding
    $claim = $native.Claim
    if (!$native.Journal -or !$binding -or !$claim -or
        $binding.Run -ne $Evidence.SessionId -or $binding.Session -ne $Evidence.SessionId -or
        $binding.Host -ne $Evidence.HostProcess -or $binding.OldProcess -ne $old.Process -or
        $binding.NewProcess -ne $new.Process -or $binding.Player -ne $old.Player -or
        $binding.OldEpoch -ne $old.Epoch -or $binding.NewEpoch -ne $new.Epoch -or
        $binding.OldPeer -ne $old.Peer -or $binding.NewPeer -ne $new.Peer -or
        $claim.OriginalRef -ne $old.AdmissionSequence -or $claim.RetirementRef -ne $retire.Sequence -or
        $claim.AdmissionRef -ne $new.Sequence) {
        throw 'Native expiry evidence differs from the observed rejoin binding'
    }
    if (!(Get-Command Read-LiveNativeBeforeExpiry -CommandType Function -ErrorAction SilentlyContinue)) {
        throw 'Missing shared native before-expiry reader'
    }
    $deadline = Read-LiveNativeBeforeExpiry -Binding $binding -Journal $native.Journal -Claim $claim
    if ($deadline.Status -cne 'before') { throw 'Missing replacement retirement before timeout' }
    $originalRow = $native.Journal.Rows[$claim.OriginalRef-1]
    $retirementRow = $native.Journal.Rows[$deadline.RetirementRef-1]
    $admissionRow = $native.Journal.Rows[$deadline.AdmissionRef-1]
    if ($originalRow.tick -gt $old.Tick -or $retirementRow.tick -lt $old.Tick -or
        $admissionRow.tick -gt $baseline.Tick -or $retirementRow.elapsedNs -ne $retire.ElapsedNs -or
        $admissionRow.elapsedNs -ne $new.ElapsedNs) {
        throw 'Native expiry events differ from the observed rejoin timing'
    }
    if ($ProofId -ceq 'crash-rejoin-inside-timeout') {
        if ($order.OriginalExitKind -cne 'Crash' -or $order.OriginalExitOrder -ge $order.ReplacementStartOrder) {
            throw 'Replacement did not follow the observed crash exit'
        }
    } elseif ($order.ReplacementAttemptOrder -ge $order.OriginalExitOrder) {
        throw 'No observed live-process overlap'
    }

    $baselineFields = if ($baseline -is [System.Collections.IDictionary]) { $baseline.Keys } else { $baseline.PSObject.Properties.Name }
    if ($baselineFields -cnotcontains 'OwnerGeneration' -or $baselineFields -cnotcontains 'RecipientOwnerGeneration' -or
        $baseline.RecipientFirstBaseline -isnot [bool] -or !$baseline.RecipientFirstBaseline -or
        $baseline.Generation -ne $new.Generation -or $baseline.Process -cne $new.Process -or
        $baseline.Body -cne $old.Body -or $baseline.Tick -lt $old.Tick -or
        $baseline.Tick -gt (Get-LiveScenarioTick $anchor 210) -or $baseline.RecipientTick -ne $baseline.Tick -or
        $baseline.Xmm -ne $expected.BaselineXmm -or $baseline.RecipientXmm -ne $baseline.Xmm -or
        $baseline.Hits -ne $expected.BaselineHits -or $baseline.RecipientHits -ne $baseline.Hits -or
        $baseline.Revision -lt 0 -or $null -eq $baseline.Revision -or $baseline.RecipientRevision -ne $baseline.Revision -or
        $null -ne $baseline.OwnerGeneration -or $null -ne $baseline.RecipientOwnerGeneration -or
        $baseline.CueIds -isnot [array] -or $baseline.CueIds.Count -ne 0) {
        throw 'Replacement baseline disagrees or replayed a cue'
    }

    $lastTick = Get-LiveScenarioTick $anchor 254
    if ($window.HostProcess -cne $Evidence.HostProcess -or $window.Body -cne $old.Body -or
        $window.RecipientProcess -cne $new.Process -or $window.RecipientTick -ne $lastTick -or
        $window.RecipientGeneration -ne $new.Generation -or
        $window.ObservedTicks -isnot [array] -or
        ($window.ObservedTicks -join '|') -cne (($baseline.Tick..$lastTick) -join '|') -or
        $window.CueIds -isnot [array] -or $window.CueIds.Count -ne $expected.NewCueCount -or
        $window.FinalXmm -ne $expected.MoveXmm -or $window.RecipientXmm -ne $window.FinalXmm -or
        $window.FinalHits -ne $expected.BaselineHits -or $window.RecipientHits -ne $window.FinalHits -or
        $window.PeakControllingGenerations -ne 1 -or $window.FinalOwnerGeneration -ne $new.Generation -or $window.RecipientOwnerGeneration -ne $window.FinalOwnerGeneration -or
        $window.FinalRevision -le $baseline.Revision -or $window.RecipientRevision -ne $window.FinalRevision -or
        $window.MotionEffects -isnot [array] -or $window.MotionEffects.Count -ne 1) {
        throw 'Missing complete single-effect motion evidence'
    }
    $effect = $window.MotionEffects[0]
    if ($effect.Generation -ne $new.Generation -or $effect.Tick -ne (Get-LiveScenarioTick $anchor 240) -or
        $effect.DeltaXmm -ne 10 -or !$effect.RequestId) { throw 'Wrong generation or movement request settled' }

    [pscustomobject]@{ProofId=$ProofId; RunId=$Evidence.RunId; ReplacementTick=$baseline.Tick; MotionTick=$effect.Tick}
}
