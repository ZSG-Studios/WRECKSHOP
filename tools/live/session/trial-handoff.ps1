#Requires -Version 7.2
# Launcher-side planning, from the staged run and independently reviewed row.
function New-LiveTrialLauncherPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $RepositoryRoot,
        [Parameter(Mandatory)][Collections.IDictionary] $Context,
        [Parameter(Mandatory)][Collections.IDictionary] $Pins,
        [Parameter(Mandatory)][Collections.IDictionary] $VerifiedStage,
        [Parameter(Mandatory)][Collections.IDictionary] $ReviewedAnchor
    )

    if ($Context.mode -cnotin 'GameplayZero','GameplayImpaired' -or $Context.active.Count -ne 1 -or
        $Context.active.Host.record.role -cne 'Host' -or $Context.active.Host.record.attempt -ne 1) {
        throw 'Trial planning requires the selected run and exactly its first Host.'
    }
    $hostRecord = $Context.active.Host.record
    $workers = @($Context.workers | Where-Object { $_.record.role -ceq 'Worker' -and
        $_.record.hostPid -eq $hostRecord.pid -and !$_.process.HasExited })
    if ($Context.active.Host.process.HasExited -or $workers.Count -ne 1 -or
        $hostRecord.authority -cne 'host.trace.jsonl.authority.jsonl' -or !$Context.paths.logs -or !$Context.paths.testing) {
        throw 'Trial planning requires the same active Host, worker and ordinary authority log.'
    }
    $owner = @{
        Run = $Context.identity; Session = $Context.identity
        HostProcess = $hostRecord.identity; WorkerProcess = $workers[0].record.identity
    }
    foreach ($key in $owner.Keys) {
        if (!(Test-LiveTrialAnchorInteger $owner[$key]) -or !(Test-LiveTrialAnchorInteger $ReviewedAnchor[$key]) -or
            $owner[$key] -ne $ReviewedAnchor[$key]) {
            throw "Reviewed trial row differs from the owned $key."
        }
    }
    $plan = @{
        RepositoryRoot = $RepositoryRoot; Mode = $Context.mode; RunName = $Context.runId
        Pins = $Pins; VerifiedStage = $VerifiedStage; ReviewedAnchor = $ReviewedAnchor
        AuthorityPath = Join-Path $Context.paths.logs 'host.trace.jsonl.authority.jsonl'
        ScratchDirectory = $Context.paths.testing
    }
    New-LiveRetainedTrialPlan @plan
}

# This module handles the DB87 public bytes. The managed owner owns actual Host results.
function New-LiveTrialAdmission {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][Collections.IDictionary] $AuthoredSelection,
        [Parameter(Mandatory)][Collections.IDictionary] $VerifiedFact,
        [Parameter(Mandatory)][string] $VerifiedRowSha256,
        [Parameter(Mandatory)][byte[]] $RetainedRowBytes
    )

    $maxGameEnvelopeRowBytes = 8192
    if (!$AuthoredSelection.IsReadOnly -or $AuthoredSelection.retained.byte_offset -ne $VerifiedFact.SourceByteOffset -or
        $AuthoredSelection.retained.byte_length -ne $VerifiedFact.SourceByteLength -or
        $RetainedRowBytes.Length -ne $VerifiedFact.SourceByteLength -or
        $RetainedRowBytes.Length -lt 1 -or $RetainedRowBytes.Length -gt $maxGameEnvelopeRowBytes -or $RetainedRowBytes[-1] -ne 10) {
        throw 'Authored selection differs from the verified SV48 byte locator.'
    }
    $factFields = [ordered]@{run='Run';session='Session';host_process='HostProcess';worker_process='WorkerProcess'
        tick='Tick';source_sequence='SourceSequence'}
    foreach ($field in $factFields.GetEnumerator()) {
        $value = $VerifiedFact[$field.Value]
        if (!(Test-LiveTrialAnchorInteger $value) -or $AuthoredSelection.retained.source[$field.Key] -ne $value -or
            $AuthoredSelection.proposal.source[$field.Key] -ne $value) {
            throw "Authored selection differs from the verified SV48 $($field.Key)."
        }
    }
    $bytes = [byte[]]$RetainedRowBytes.Clone()
    $rowDigest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    if ($VerifiedRowSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $rowDigest -cne $VerifiedRowSha256) {
        throw 'Retained native row bytes differ from the independent SV48 row pin.'
    }
    # Strip precisely the retained row terminator. A second newline is data,
    # so the single-row check below must reject it.
    $length = $bytes.Length - 1
    if ($length -gt 0 -and $bytes[$length-1] -eq 13) { $length-- }
    $line = [Text.UTF8Encoding]::new($false,$true).GetString($bytes,0,$length)
    if ($line.IndexOfAny([char[]]@(13,10)) -ge 0) { throw 'Retained SV48 bytes must contain exactly one row.' }
    $row = $line | ConvertFrom-Json -AsHashtable
    if ($row -isnot [Collections.IDictionary] -or $row.kind -cne 'laneCommit' -or $row.snapshotStatus -cne 'observed' -or
        $row.snapshot -isnot [Collections.IDictionary] -or !(Test-LiveTrialAnchorInteger $row.snapshot.bodyId) -or
        !(Test-LiveTrialAnchorInteger $row.tick) -or !(Test-LiveTrialAnchorInteger $row.sequence) -or
        $row.tick -ne $VerifiedFact.Tick -or $row.sequence -ne $VerifiedFact.SourceSequence) {
        throw 'Retained native row differs from the verified SV48 observation.'
    }
    function ConvertTo-LiveTrialSelectionBytes {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)][Collections.IDictionary] $AuthoredSelection,
            [Parameter(Mandatory)][byte[]] $RetainedRowBytes
        )

        $scope = $AuthoredSelection.scope
        $proposal = $AuthoredSelection.proposal
        $retained = $AuthoredSelection.retained
        $mode = switch -CaseSensitive ($proposal.mode) {
            'Zero' { [uint64]0 }
            'Impaired' { [uint64]1 }
            default { throw 'Unknown exact typed trial mode.' }
        }
        if ($AuthoredSelection.schema -ne 1 -or $scope.project_schema -ne 3 -or
            $scope.passive_b -isnot [bool] -or !$scope.passive_b -or
            $AuthoredSelection.minimum_lead -ne 2700 -or $RetainedRowBytes.Length -lt 1 -or
            $RetainedRowBytes.Length -gt $maxGameEnvelopeRowBytes -or $retained.byte_length -ne $RetainedRowBytes.Length -or
            $RetainedRowBytes[-1] -ne 10) {
            throw 'Trial selection schema, passive role, lead or exact source row differs from DB87.'
        }
        # RP42 has separately checked the proposal, scope and retained observation.
        $writer = [IO.BinaryWriter]::new([IO.MemoryStream]::new())
        try {
            $writer.Write([Text.Encoding]::ASCII.GetBytes('WSGTSEL1'))
            $writer.Write([uint64]1)
            $writer.Write([uint64]3)
            $writer.Write($mode)
            foreach ($key in 'run','session','host_process','worker_process') {
                $writer.Write([uint64]$scope.identity[$key])
            }
            foreach ($key in 'stage_sha256','host_sha256','client_sha256','incompatible_sha256','worker_sha256','script_a_sha256') {
                $digest = [byte[]]$scope[$key]
                if ($digest.Length -ne 32 -or !($digest | Where-Object { $_ -ne 0 } | Select-Object -First 1)) {
                    throw "Missing exact authored trial digest: $key."
                }
                $writer.Write($digest)
            }
            $writer.Write([uint64]1)
            foreach ($key in 'run','session','host_process','worker_process','tick','source_sequence') {
                $writer.Write([uint64]$proposal.source[$key])
            }
            foreach ($key in 'anchor_tick','segment_tick','final_tick') { $writer.Write([uint64]$proposal[$key]) }
            foreach ($key in 'run','session','host_process','worker_process','tick','source_sequence') {
                $writer.Write([uint64]$retained.source[$key])
            }
            $writer.Write([uint64]$retained.byte_offset)
            $writer.Write([uint64]$retained.byte_length)
            $writer.Write([Security.Cryptography.SHA256]::HashData($RetainedRowBytes))
            $writer.Write([uint64]$AuthoredSelection.minimum_lead)
            $writer.Write([uint64]0)
            $writer.Write([byte[]]::new(64))
            $writer.Flush()
            if ($writer.BaseStream.Length -ne 512) { throw 'Unexpected DB87 selection size.' }
            ,$writer.BaseStream.ToArray()
        } finally {
            $writer.Dispose()
        }
    }

    $selectionBytes = ConvertTo-LiveTrialSelectionBytes -AuthoredSelection $AuthoredSelection -RetainedRowBytes $bytes
    New-TrialSelectionReadOnlyRecord @{
        AuthoredSelection=$AuthoredSelection
        VerifiedFact=(New-TrialSelectionReadOnlyRecord $VerifiedFact)
        RowSha256=$rowDigest
        SelectionHex=[Convert]::ToHexString($selectionBytes)
        SelectionSha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($selectionBytes))
    }
}

function Confirm-LiveTrialLauncherAcceptance {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][Collections.IDictionary] $Admission,
        [Parameter(Mandatory)][byte[]] $ObservedResultBytes,
        [Parameter(Mandatory)][Collections.IDictionary] $OwnerVerifiedReceipt
    )

    if ($ObservedResultBytes.Length -ne 512 -or
        [Text.Encoding]::ASCII.GetString($ObservedResultBytes, 0, 8) -cne 'WSGTRES1' -or
        [BitConverter]::ToUInt64($ObservedResultBytes, 440) -ne 1) {
        throw 'Only the complete managed Host Bound result can reach trial clients.'
    }
    # This is the managed owner's independently observed typed result, not the plan.
    if (!$Admission.IsReadOnly -or !$Admission.AuthoredSelection.IsReadOnly -or !$Admission.VerifiedFact.IsReadOnly) {
        throw 'Require the originally frozen trial admission.'
    }
    $expected = [Convert]::FromHexString($Admission.SelectionHex)
    if ($expected.Length -ne 512 -or [Text.Encoding]::ASCII.GetString($expected,0,8) -cne 'WSGTSEL1' -or
        [Convert]::ToHexString($expected,400,32) -cne $Admission.RowSha256 -or
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($expected)) -cne $Admission.SelectionSha256) {
        throw 'Original admitted selection bytes differ from their retained pin.'
    }
    $confirmed = Confirm-LiveTrialSelectionResult -AuthoredSelection $Admission.AuthoredSelection -ObservedReceipt $OwnerVerifiedReceipt
    $magic = [Text.Encoding]::ASCII.GetBytes('WSGTRES1')
    [Array]::Copy($magic, $expected, $magic.Length)
    $expected[440] = 1
    if ([Convert]::ToHexString($expected) -cne [Convert]::ToHexString($ObservedResultBytes)) {
        throw 'Managed Host result bytes differ from the verified selection and Bound.'
    }
    $confirmed
}

function Get-LiveTrialLauncherWorkspace {
    param([string] $RepositoryRoot, [Collections.IDictionary] $Context)

    if ($Context.mode -cnotin 'GameplayZero','GameplayImpaired') { throw 'Trial workspace requires an explicit selected mode.' }
    $suffix = if ($Context.mode -ceq 'GameplayZero') { 'gameplay-zero' } else { 'gameplay-impaired' }
    $run = $Context.runId
    if ($run -cnotmatch ('\A\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}(?:_\d{2,})?-' + $suffix + '\z')) {
        throw 'Trial workspace must retain the exact selected run label.'
    }
    $workspace = [IO.Path]::GetFullPath((Join-Path $RepositoryRoot ".data/testing/experiences/movement/multiplayer/$run"))
    if ($workspace -ine [IO.Path]::GetFullPath($Context.paths.testing)) {
        throw 'Trial fixture is outside the owned testing workspace.'
    }
    Assert-ValidationDirectory $workspace
    $workspace
}

function New-LiveTrialLauncherHandoff {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $RepositoryRoot,
        [Parameter(Mandatory)][Collections.IDictionary] $Context,
        [Parameter(Mandatory)][Collections.IDictionary] $Pins,
        [Parameter(Mandatory)][Collections.IDictionary] $VerifiedStage,
        [Parameter(Mandatory)][Collections.IDictionary] $ReviewedAnchor,
        [Parameter(Mandatory)][Collections.IDictionary] $VerifiedRetainedFact,
        [Parameter(Mandatory)][string] $VerifiedRowSha256,
        [Parameter(Mandatory)][byte[]] $VerifiedRetainedRowBytes,
        [Parameter(Mandatory)][string] $ReviewedIncompatibleSha256
    )

    $workspace = Get-LiveTrialLauncherWorkspace $RepositoryRoot $Context
    foreach ($leaf in 'game-selection.bin','game-acceptance.bin','game-acceptance.pending') {
        if (Test-Path -LiteralPath (Join-Path $workspace $leaf)) { throw "Trial fixture leaf already exists: $leaf." }
    }
    $planArgs = @{
        RepositoryRoot=$RepositoryRoot; Context=$Context; Pins=$Pins
        VerifiedStage=$VerifiedStage; ReviewedAnchor=$ReviewedAnchor
    }
    $plan = New-LiveTrialLauncherPlan @planArgs
    $typedArgs = @{ RetainedPlan=$plan; RetainedFact=$VerifiedRetainedFact; ReviewedIncompatibleSha256=$ReviewedIncompatibleSha256 }
    $authored = New-LiveTrialSelectionRecord @typedArgs
    $admission = New-LiveTrialAdmission -AuthoredSelection $authored -VerifiedFact $VerifiedRetainedFact -VerifiedRowSha256 $VerifiedRowSha256 -RetainedRowBytes $VerifiedRetainedRowBytes
    # Host admission validates this original authored script before it can bind.
    $script=$plan.TrialPlan.AuthorAdapter.Script
    $expectedLeaf=if($Context.mode -ceq 'GameplayZero'){'supplemental-gameplay-zero-A.txt'}else{'supplemental-gameplay-impaired-A.txt'}
    if($script.FileName -cne $expectedLeaf -or $script.Bytes -isnot [byte[]]){throw 'Original authored trial script unavailable before selection.'}
    $scriptBytes=[byte[]]$script.Bytes.Clone()
    $scriptDigest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($scriptBytes))
    if($scriptDigest -cne $script.Sha256 -or $scriptDigest -cne [Convert]::ToHexString([byte[]]$admission.AuthoredSelection.scope.script_a_sha256)){throw 'Original authored trial script pin differs before selection.'}
    $scriptPath=Join-Path $workspace $expectedLeaf
    $scriptFile=[IO.File]::Open($scriptPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try{$scriptFile.Write($scriptBytes,0,$scriptBytes.Length)}finally{$scriptFile.Dispose()}
    $bytes = [Convert]::FromHexString($admission.SelectionHex)
    $path = Join-Path $workspace 'game-selection.bin'
    $writer = [IO.File]::Open($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try {
        $writer.Write($bytes, 0, $bytes.Length)
        $writer.Flush($true)
    } finally { $writer.Dispose() }
    [ordered]@{
        Run = $Context.runId; Mode = $Context.mode; Plan = $plan; Admission = $admission
        SelectionSha256 = $admission.SelectionSha256
    }
}

function Read-LiveTrialLauncherBound {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $RepositoryRoot,
        [Parameter(Mandatory)][Collections.IDictionary] $Context,
        [Parameter(Mandatory)][Collections.IDictionary] $Handoff,
        [Parameter(Mandatory)][Collections.IDictionary] $OwnerVerifiedReceipt
    )

    $workspace = Get-LiveTrialLauncherWorkspace $RepositoryRoot $Context
    if ($Context.mode -cne $Handoff.Mode -or $Context.runId -cne $Handoff.Run -or
        $Context.active.Count -ne 1 -or $Context.active.Host.process.HasExited -or
        $Context.identity -ne $Handoff.Admission.AuthoredSelection.scope.identity.run -or
        $Context.active.Host.record.identity -ne $Handoff.Admission.AuthoredSelection.scope.identity.host_process -or
        (Test-Path -LiteralPath (Join-Path $workspace 'game-acceptance.pending')) -or
        (Get-FileHash -LiteralPath (Join-Path $workspace 'game-selection.bin')).Hash -cne $Handoff.SelectionSha256) {
        throw 'Trial Bound must come from the same still-owned Host and immutable selection.'
    }
    $resultPath = Join-Path $workspace 'game-acceptance.bin'
    $file = Get-Item -LiteralPath $resultPath -ErrorAction Stop
    if ($file.PSIsContainer -or $file.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or $file.Length -ne 512) {
        throw 'Trial Bound requires the complete ordinary managed result.'
    }
    $receiptArgs = @{
        Admission=$Handoff.Admission
        ObservedResultBytes=[IO.File]::ReadAllBytes($file.FullName); OwnerVerifiedReceipt=$OwnerVerifiedReceipt
    }
    $bound = Confirm-LiveTrialLauncherAcceptance @receiptArgs
    $roles = $Handoff.Plan.TrialPlan.RoleInputs
    $clientPin = [Convert]::ToHexString([byte[]]$Handoff.Admission.AuthoredSelection.scope.client_sha256)
    $scriptPin = [Convert]::ToHexString([byte[]]$Handoff.Admission.AuthoredSelection.scope.script_a_sha256)
    if ($roles.A.Role -cne 'A' -or $roles.B.Role -cne 'B' -or
        $roles.A.Participant -cne 'A:1' -or $roles.B.Participant -cne 'B:1' -or
        $roles.A.SegmentTick -ne $bound.segment_tick -or $roles.B.SegmentTick -ne $bound.segment_tick -or
        $roles.A.ImageSha256 -cne $clientPin -or $roles.B.ImageSha256 -cne $clientPin -or
        $roles.A.Input.Bytes -isnot [byte[]] -or
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($roles.A.Input.Bytes)) -cne $scriptPin -or
        $null -ne $roles.B.Input) { throw 'Accepted trial client roles or authored script changed.' }
    [ordered]@{
        Bound = $bound
        ResultSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($receiptArgs.ObservedResultBytes))
        ClientA = @{ Prefix=@('--gameplay-fixture',$Handoff.Mode,'A','--'); RolePlan=$roles.A }
        ClientB = @{ Prefix=@('--gameplay-fixture',$Handoff.Mode,'B','--'); RolePlan=$roles.B }
    }
}

