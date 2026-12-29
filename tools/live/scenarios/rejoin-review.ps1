#Requires -Version 7.2

function Copy-LiveRejoinReviewInput([string]$Name, [string]$Path, [string]$Digest, [string]$Destination) {
    if ($Digest -cnotmatch '\A[A-F0-9]{64}\z') { throw "Missing independent pin for $Name" }
    $source = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($source -isnot [IO.FileInfo] -or $source.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
        throw "Expected an ordinary public file for $Name"
    }
    $stream = [IO.File]::Open($source.FullName, 'Open', 'Read', 'Read')
    try {
        if (!$stream.Length -or $stream.Length -gt 67108864) { throw "Invalid public byte length for $Name" }
        $bytes = [IO.BinaryReader]::new($stream).ReadBytes([int]$stream.Length)
        if ($bytes.Length -ne $stream.Length) { throw "Incomplete read for $Name" }
    } finally { $stream.Dispose() }
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $Digest) {
        throw "Original bytes differ for $Name"
    }
    $file = [IO.File]::Open($Destination, 'CreateNew', 'Write', 'Read')
    try { $file.Write($bytes,0,$bytes.Length) } finally { $file.Dispose() }
}

function Assert-LiveRejoinReviewPlan($Plan, $Registry, [string]$ProofId, [long]$Anchor, $Files) {
    $variant = $Registry.Variants[$ProofId]
    if (!$variant -or $Plan.ProofId -cne $ProofId -or $Plan.AnchorTick -ne $Anchor -or
        $Plan.TimeoutSeconds -ne $Registry.TimeoutSeconds -or $Plan.Steps.Count -ne $variant.Steps.Count) {
        throw 'Materialized rejoin plan differs from its reviewed proof and anchor'
    }
    $bounds = @{Tick='Tick'; By='ByTick'; Before='BeforeTick'}
    for ($i=0; $i -lt $variant.Steps.Count; $i++) {
        $declared = $variant.Steps[$i]
        $actual = $Plan.Steps[$i]
        foreach ($key in $declared.Keys) {
            if ($bounds.ContainsKey($key)) {
                if ($actual[$bounds[$key]] -ne (Get-LiveScenarioTick $Anchor $declared[$key])) {
                    throw "Materialized rejoin bound differs at step $i"
                }
            } elseif ($actual[$key] -cne $declared[$key]) {
                throw "Materialized rejoin action differs at step $i"
            }
        }
        if ($declared.Action -ceq 'Start' -and $declared.Role -cin @('BOriginal','BReplacement')) {
            $rows = @(Get-LiveRejoinVariantInput $Registry $ProofId $declared.Role $Anchor)
            $plannedBytes = [Text.Encoding]::ASCII.GetBytes(($rows -join [char]10) + "`n")
            $expected = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($plannedBytes))
            if ($actual.ScriptSha256 -cne $expected -or
                (Get-FileHash -LiteralPath $Files["$($declared.Role)Script"]).Hash -cne $expected) {
                throw "Materialized rejoin script differs for $($declared.Role)"
            }
        }
    }
}

function Read-LiveRejoinReviewRecipient([string]$Directory, [string]$Name, [long]$Process) {
    $lines = @(Read-ObservationLog $Directory $Name)
    $observed = Read-ObservationClient $lines
    $observed.Process = $Process
    $inputs = [Collections.Generic.List[object]]::new()
    $cueIndex = 0
    $lastConfirmationLine = 0
    for ($i=0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line.StartsWith('client_observation ',[StringComparison]::Ordinal)) {
            $lastConfirmationLine = $i+1
        } elseif ($line.StartsWith('client_cue ',[StringComparison]::Ordinal)) {
            $observed.cues[$cueIndex++].line = $i+1
        } elseif ($line.StartsWith('client_input ',[StringComparison]::Ordinal)) {
            if ($line -cnotmatch '\Aclient_input local_us=[0-9]+ epoch=([0-9]+) sequence=([0-9]+) confirmed_tick=([0-9]+) target_tick=([0-9]+) action=(take|release|left|right|neutral)\z') {
                throw 'Malformed public client input observation'
            }
            # Dispatch reads the final confirmed state after the update drains its observations.
            $confirmed = $observed.snapshots[[string]$Matches[3]]
            if (!$confirmed -or $confirmed.line -ne $lastConfirmationLine) {
                throw 'Rejoin input does not cite the latest preceding confirmation'
            }
            $inputs.Add(@{epoch=[long]$Matches[1]; sequence=[long]$Matches[2]; confirmedTick=[long]$Matches[3]
                targetTick=[long]$Matches[4]; action=$Matches[5]; line=$i+1})
        }
    }
    $observed.inputs = $inputs.ToArray()
    $observed.cues = $observed.cues.ToArray()
    $observed
}

function Assert-LiveRejoinReviewObserver([string]$ObserverPath, $Observer, $Collection, $Reviewed, [string]$ProofId) {
    if ([IO.Path]::GetFileName($ObserverPath) -cne 'rejoin-observer.json' -or
        $collection.ObserverSha256 -cne $Reviewed.ObserverSha256 -or
        $observer.SchemaVersion -ne 1 -or $observer.ProofId -cne $ProofId -or
        $observer.RunId -cne $Reviewed.RunId -or $observer.SessionId -ne $Reviewed.SessionId -or
        $observer.HostProcess -ne $Reviewed.Roles.Host -or $observer.Clock -cne 'launcher-stopwatch') {
        throw 'Owned-process observer differs from the independently pinned collection'
    }
}

function Invoke-LiveRejoinReview {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('crash-rejoin-inside-timeout','concurrent-same-player')][string]$ProofId,
        [Parameter(Mandatory)][Collections.IDictionary]$Paths,
        [Parameter(Mandatory)][Collections.IDictionary]$Reviewed,
        [Parameter(Mandatory)][string]$ReviewDirectory
    )
    $modules = @(
        '../trace.ps1',
        '../session/native-before-expiry.ps1',
        '../session/replacement.ps1',
        'rejoin.ps1',
        'rejoin-lifecycle.ps1',
        'rejoin-observations.ps1',
        'rejoin-receipt.ps1'
    )
    $comparerDigests = [ordered]@{}
    foreach ($module in $modules + @('../observations.ps1','plan.ps1','input.ps1')) {
        $path = Join-Path $PSScriptRoot $module
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing reviewed rejoin module: $module" }
        $digest = (Get-FileHash -LiteralPath $path -ErrorAction Stop).Hash
        if ($digest -cne $Reviewed.Comparers[$module]) { throw "Rejoin module differs from the reviewed pin: $module" }
        $comparerDigests[$module] = $digest
    }
    $comparerDigests['rejoin-review.ps1'] = (Get-FileHash -LiteralPath "$PSScriptRoot/rejoin-review.ps1").Hash
    if ($comparerDigests['rejoin-review.ps1'] -cne $Reviewed.Comparers['rejoin-review.ps1']) {
        throw 'Rejoin review entry differs from the reviewed pin'
    }
    foreach ($module in $modules) { . (Join-Path $PSScriptRoot $module) }
    foreach ($helper in 'Read-ObservationLog','Read-ObservationJson','Assert-ObservationSequence','Read-ObservationClient',
        'Get-LiveRejoinVariantInput','Get-LiveRejoinLifecycleEvidence','ConvertTo-LiveRejoinObservation','Assert-LiveRejoinReceipt') {
        if (!(Get-Command $helper -CommandType Function -ErrorAction SilentlyContinue)) { throw "Missing reviewed rejoin helper: $helper" }
    }
    $output = [IO.Path]::GetFullPath($ReviewDirectory)
    $dataRoot = [IO.Path]::GetFullPath("$PSScriptRoot/../../../.data")
    $parent = [IO.DirectoryInfo]::new($output).Parent
    if (!$output.StartsWith($dataRoot + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase) -or
        (Test-Path -LiteralPath $output)) { throw 'Review directory must be a new child of repository .data' }
    for ($directory = $parent; $directory; $directory = $directory.Parent) {
        if (!(Test-Path -LiteralPath $directory.FullName)) { continue }
        $item = Get-Item -LiteralPath $directory.FullName -Force -ErrorAction Stop
        if (!$item.PSIsContainer -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) { throw 'Review parent is not ordinary' }
    }
    $null = New-Item -ItemType Directory -Path $output -ErrorAction Stop
    $files = @{}
    foreach ($name in 'Result','Launcher','Collection','MaterializedPlan','Registry','Journal','Host','BOriginalCapture',
        'BReplacementCapture','BOriginalLog','BReplacementLog','BOriginalScript','BReplacementScript','Observer') {
        $suffix = if ($name -ceq 'Registry') { '.psd1' } else { '.txt' }
        $files[$name] = Join-Path $output ($name + $suffix)
        Copy-LiveRejoinReviewInput $name $Paths[$name] $Reviewed["${name}Sha256"] $files[$name]
    }
    $json = @{}
    foreach ($key in 'Result','Launcher','Collection','MaterializedPlan','Observer') {
        $json[$key] = Get-Content -LiteralPath $files[$key] -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop
    }
    $result = $json.Result
    $launcher = $json.Launcher
    $collection = $json.Collection
    if ($result.result -cne 'pass' -or $null -eq $result.exitCode -or $result.exitCode -ne 0 -or
        $result.coverage -cne $ProofId -or $result.mode -cne 'RejoinVariant' -or
        $launcher.scope -cne 'windows-live-rejoin-variant' -or $launcher.variant -cne $ProofId -or
        $result.run -cne $Reviewed.RunId -or $launcher.runId -cne $Reviewed.RunId -or
        $result.sessionId -ne $Reviewed.SessionId -or $launcher.sessionId -ne $Reviewed.SessionId -or
        $collection.RunId -cne $Reviewed.RunId -or $collection.ProofId -cne $ProofId -or
        $collection.CollectionComplete -isnot [bool] -or !$collection.CollectionComplete) {
        throw 'Review inputs lack the selected completed variant collection'
    }
    foreach ($pair in @(@('SourceSha256','sourceSha256'),@('StageManifestSha256','stageManifestSha256'),@('PinsSha256','pinsSha256'),
        @('MaterializedPlanSha256','materializedPlanSha256'),@('RegistrySha256','variantRegistrySha256'),
        @('CollectionSha256','variantCollectionSha256'))) {
        $pin,$field = $pair
        if ($Reviewed[$pin] -cnotmatch '\A[A-F0-9]{64}\z' -or $launcher[$field] -cne $Reviewed[$pin]) {
            throw "Launcher differs from independent $pin"
        }
    }
    if ($result.launcherSha256 -cne $Reviewed.LauncherSha256 -or $result.variantCollectionSha256 -cne $Reviewed.CollectionSha256 -or
        $collection.NativeExpiry.JournalSha256 -cne $Reviewed.JournalSha256 -or
        $collection.AnchorTick -ne $launcher.anchorTick) { throw 'Closed receipt chain differs from independent pins' }
    foreach ($role in 'server','client','worker','module') {
        if ($Reviewed.Artifacts[$role] -cnotmatch '\A[A-F0-9]{64}\z' -or $launcher.artifacts[$role] -cne $Reviewed.Artifacts[$role]) {
            throw "Published artifact differs for $role"
        }
    }

    $seen = [Collections.Generic.HashSet[long]]::new()
    foreach ($role in 'Host','B','BClean') {
        $identity = $Reviewed.Roles[$role]
        Assert-ObservationNumber $identity "reviewed $role process identity" 1
        if (!$seen.Add($identity) -or $launcher.roleIdentities[$role] -ne $identity) {
            throw "Launcher differs from reviewed $role process"
        }
    }
    $variantIdentity = @{
        RunId=$Reviewed.RunId; SessionId=$Reviewed.SessionId; AnchorTick=$launcher.anchorTick
        HostProcess=$Reviewed.Roles.Host; BOriginal=$Reviewed.Roles.B; BReplacement=$Reviewed.Roles.BClean
        AuthorityJournalSha256=$Reviewed.JournalSha256
    }
    $registry = Import-PowerShellDataFile -LiteralPath $files.Registry
    Assert-LiveRejoinReviewPlan $json.MaterializedPlan $registry $ProofId $variantIdentity.AnchorTick $files
    $authority = @(Read-ObservationJson @(Read-ObservationLog $output 'Journal.txt'))
    if ($authority.Count -lt 3 -or $authority[0].kind -cne 'authorityCapture' -or
        $authority[0].runId -ne $Reviewed.SessionId -or $authority[0].sessionId -ne $Reviewed.SessionId -or
        $authority[0].process -ne $Reviewed.Roles.Host) { throw 'Original public authority capture differs from the reviewed Host' }
    $journal = @{Header=$authority[0]; Rows=@($authority[1..($authority.Count-2)]); Footer=$authority[-1]}
    if ($journal.Footer.kind -cne 'end' -or $journal.Footer.complete -isnot [bool] -or !$journal.Footer.complete -or
        $journal.Footer.stopComplete -isnot [bool] -or !$journal.Footer.stopComplete -or
        $journal.Footer.incompleteTicks -ne 0 -or $journal.Footer.workerTelemetryDrops -ne 0) {
        throw 'Missing complete authority footer'
    }
    Assert-ObservationSequence $journal.Rows $journal.Footer.attempted $journal.Footer.written $journal.Footer.droppedRecords
    $records = @{}
    foreach ($role in 'Host','B','BClean') {
        $matchesForRole = @($launcher.processes | Where-Object role -CEQ $role)
        $attempt = if ($role -ceq 'BClean') { 2 } else { 1 }
        if ($matchesForRole.Count -ne 1 -or $matchesForRole[0].identity -ne $Reviewed.Roles[$role] -or
            $matchesForRole[0].attempt -ne $attempt -or $null -eq $matchesForRole[0].exit) {
            throw "Closed launcher process record differs for $role"
        }
        $records[$role] = $matchesForRole[0]
    }
    foreach ($pair in @(@('Host','Host','trace'),@('Journal','Host','authority'),@('BOriginalCapture','B','trace'),
        @('BReplacementCapture','BClean','trace'),@('BOriginalLog','B','log'),@('BReplacementLog','BClean','log'))) {
        $name,$role,$field = $pair
        if ([IO.Path]::GetFileName($Paths[$name]) -cne $records[$role][$field]) {
            throw "Original public basename differs for $name"
        }
    }
    $observer = $json.Observer
    Assert-LiveRejoinReviewObserver $Paths.Observer $observer $collection $Reviewed $ProofId

    $recipients = @{}
    $lifecycleInputs = @{}
    foreach ($role in 'Host','BOriginal','BReplacement') {
        $physicalId = if ($role -ceq 'Host') { $variantIdentity.HostProcess } else { $variantIdentity[$role] }
        $name = if ($role -ceq 'Host') { 'Host' } else { "${role}Capture" }
        $kind = if ($role -ceq 'Host') { 'authority' } else { 'client' }
        $captureLines = @(Read-ObservationLog $output "$name.txt")
        $capture = @(Read-ObservationJson $captureLines)
        if (!$capture.Count -or $capture[0].kind -cne 'capture' -or $capture[0].schemaVersion -ne 1 -or
            $capture[0].role -cne $kind -or $capture[0].process -ne $physicalId -or
            $capture[0].runId -ne $Reviewed.SessionId -or $capture[0].sessionId -ne $Reviewed.SessionId) {
            throw "Public capture identity differs for $role"
        }
        if ($role -cne 'Host') {
            $recipients[$role] = Read-LiveRejoinReviewRecipient $output "${role}Log.txt" $physicalId
            $lifecycleInputs[$role] = @{
                LogName=[IO.Path]::GetFileName($Paths["${role}Log"])
                LogSha256=$Reviewed["${role}LogSha256"]
                TraceName=[IO.Path]::GetFileName($Paths["${role}Capture"])
                TraceSha256=$Reviewed["${role}CaptureSha256"]
                Header=$captureLines[0]
                Lines=@(Read-ObservationLog $output "${role}Log.txt")
            }
        }
    }
    $lifecycleReview = @{
        ProofId=$ProofId; RunId=$Reviewed.RunId; SessionId=$Reviewed.SessionId; AnchorTick=$variantIdentity.AnchorTick
        SourceSha256=$Reviewed.SourceSha256; PinsSha256=$Reviewed.PinsSha256; Artifacts=$Reviewed.Artifacts
        MaterializedPlanSha256=$Reviewed.MaterializedPlanSha256; VariantRegistrySha256=$Reviewed.RegistrySha256
        VariantCollectionSha256=$Reviewed.CollectionSha256; ObserverSha256=$Reviewed.ObserverSha256
        OriginalLogSha256=$Reviewed.BOriginalLogSha256; OriginalTraceSha256=$Reviewed.BOriginalCaptureSha256
        ReplacementLogSha256=$Reviewed.BReplacementLogSha256; ReplacementTraceSha256=$Reviewed.BReplacementCaptureSha256
    }
    $origins = Get-LiveRejoinLifecycleEvidence -Launcher $launcher -Collection $collection -Reviewed $lifecycleReview -Original $lifecycleInputs.BOriginal -Replacement $lifecycleInputs.BReplacement -ProcessEvidence $observer
    if ($origins.Status -cne 'proved') { throw "Independent rejoin lifecycle remains unavailable: $($origins.Reason)" }
    $evidence = ConvertTo-LiveRejoinObservation -ProofId $ProofId -Registry $registry -Plan $json.MaterializedPlan -Identity $variantIdentity -Journal $journal -Recipients $recipients -Origins $origins
    if ($evidence -isnot [Collections.IDictionary]) { throw 'No independently normalized rejoin observations' }
    $files.Evidence = Join-Path $output 'independent-observations.json'
    $evidence | ConvertTo-Json -Depth 24 -WarningAction Stop | Set-Content -LiteralPath $files.Evidence -Encoding utf8
    $verified = @{
        ResultSha256=$Reviewed.ResultSha256; RegistrySha256=$Reviewed.RegistrySha256
        JournalSha256=$Reviewed.JournalSha256; EvidenceSha256=(Get-FileHash -LiteralPath $files.Evidence).Hash
    }
    $verdict = Assert-LiveRejoinReceipt -ProofId $ProofId -Paths $files -Reviewed $verified
    $verdict.ReviewedInputs = $Reviewed
    $verdict.ComparerSha256 = $comparerDigests
    $verdict | ConvertTo-Json -Depth 24 -WarningAction Stop | Set-Content -LiteralPath (Join-Path $output 'review-result.json') -Encoding utf8
    $verdict
}
