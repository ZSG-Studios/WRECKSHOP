#Requires -Version 7.2

function Read-LiveRejoinPinnedText([string]$Path, [string]$Sha256, [string]$Subject, [switch]$TerminalJournal) {
    if ($Sha256 -cnotmatch '\A[0-9A-F]{64}\z') { throw "Missing reviewed $Subject digest" }
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($item -isnot [IO.FileInfo] -or $item.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
        throw "$Subject is not an ordinary file"
    }
    $stream = [IO.File]::Open($item.FullName, 'Open', 'Read', 'Read')
    try {
        if (!$stream.Length -or $stream.Length -gt 8388608) { throw "Invalid $Subject byte length" }
        $bytes = [byte[]]::new([int]$stream.Length)
        $offset = 0
        while ($offset -lt $bytes.Length) {
            $count = $stream.Read($bytes,$offset,$bytes.Length-$offset)
            if (!$count) { throw "$Subject ended during the pinned read" }
            $offset += $count
        }
    } finally { $stream.Dispose() }
    $actual = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    if ($actual -cne $Sha256) { throw "$Subject bytes differ from the reviewed digest" }
    if ($TerminalJournal -and $bytes[-1] -ne 10) { throw 'Incomplete terminal authority line' }
    [Text.UTF8Encoding]::new($false,$true).GetString($bytes).TrimStart([char]0xfeff)
}

function Assert-LiveRejoinReceipt {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('crash-rejoin-inside-timeout','concurrent-same-player')][string]$ProofId,
        [Parameter(Mandatory)][Collections.IDictionary]$Paths,
        [Parameter(Mandatory)][Collections.IDictionary]$Reviewed
    )
    # Reviewed pins come from independent review of the completed capture and
    # normalization. Paths are explicitly supplied public files, never read
    # from receipt contents.
    $result = (Read-LiveRejoinPinnedText $Paths.Result $Reviewed.ResultSha256 'result') | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop
    if ($result.result -cne 'pass' -or $null -eq $result.exitCode -or $result.exitCode -ne 0 -or
        $result.mode -cne 'RejoinVariant' -or $result.evidenceLayer -cne 'rejoin-variant-collection' -or
        $result.coverage -cne $ProofId -or !$result.run -or $result.skipped.Count -ne 0 -or
        $result.launcher -cne 'launcher.json' -or $result.variantCollection -cne 'rejoin-collection.json' -or
        $result.materializedPlan -cne 'materialized-plan.json') { throw 'Rejoin collection result is incomplete or mismatched' }

    $launcher = (Read-LiveRejoinPinnedText $Paths.Launcher $result.launcherSha256 'launcher') | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop
    if ($launcher.schemaVersion -ne 1 -or $launcher.mode -cne $result.mode -or
        $launcher.scope -cne 'windows-live-rejoin-variant' -or $launcher.variant -cne $ProofId -or
        $launcher.runId -cne $result.run -or $launcher.sessionId -ne $result.sessionId -or
        $launcher.subject -cne $result.subject -or $launcher.variantCollection -cne $result.variantCollection -or
        $launcher.variantCollectionSha256 -cne $result.variantCollectionSha256 -or
        $launcher.variantRegistrySha256 -cne $Reviewed.RegistrySha256 -or
        $result.variantRegistrySha256 -cne $Reviewed.RegistrySha256 -or
        $launcher.materializedPlan -cne $result.materializedPlan -or
        $launcher.materializedPlanSha256 -cne $result.materializedPlanSha256) { throw 'Launcher receipt differs from the selected run' }

    $collection = (Read-LiveRejoinPinnedText $Paths.Collection $result.variantCollectionSha256 'collection') | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop
    $native = $collection.NativeExpiry
    $binding = $native.Binding
    if ($collection.SchemaVersion -ne 1 -or $collection.CollectionComplete -isnot [bool] -or !$collection.CollectionComplete -or
        $collection.NativeStatus -cne 'before' -or !$binding -or !$native.Claim -or
        $collection.ProofId -cne $ProofId -or $collection.RunId -cne $result.run -or
        $collection.AnchorTick -ne $launcher.anchorTick -or $collection.HostProcess -ne $binding.Host -or
        $collection.RegistrySha256 -cne $Reviewed.RegistrySha256 -or
        $collection.MaterializedPlan -cne $result.materializedPlan -or
        $collection.MaterializedPlanSha256 -cne $result.materializedPlanSha256 -or
        $binding.Run -ne $result.sessionId -or $binding.Session -ne $result.sessionId) { throw 'Collection differs from the completed variant binding' }

    foreach ($seat in @(@('Host','Host'),@('B','OldProcess'),@('BClean','NewProcess'))) {
        $role, $key = $seat
        if ($launcher.roleIdentities[$role] -ne $binding[$key]) { throw 'Launcher role differs from the completed variant binding' }
    }
    $null = Read-LiveRejoinPinnedText $Paths.MaterializedPlan $result.materializedPlanSha256 'materialized plan'
    $null = Read-LiveRejoinPinnedText $Paths.Registry $Reviewed.RegistrySha256 'variant registry'
    $registry = Import-PowerShellDataFile -LiteralPath $Paths.Registry
    # Refuse a changed registry around the standard data-file reader.
    $null = Read-LiveRejoinPinnedText $Paths.Registry $Reviewed.RegistrySha256 'variant registry'

    $journalText = Read-LiveRejoinPinnedText $Paths.Journal $Reviewed.JournalSha256 'terminal journal' -TerminalJournal
    if ($native.JournalSha256 -cne $Reviewed.JournalSha256) { throw 'Terminal journal differs from the collection digest' }
    $lines = $journalText.Substring(0,$journalText.Length-1).Split([char]10)
    $records = @(
        foreach ($line in $lines) {
            if (!$line.Trim() -or $line.Length -gt 65536) { throw 'Invalid terminal authority line' }
            $row = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 16 -ErrorAction Stop
            if ($row -isnot [Collections.IDictionary]) { throw 'Invalid terminal authority object' }
            $row
        }
    )
    if ($records.Count -lt 3) { throw 'Terminal authority journal has no observations' }

    $observed = (Read-LiveRejoinPinnedText $Paths.Evidence $Reviewed.EvidenceSha256 'independent observations') | ConvertFrom-Json -AsHashtable -Depth 32 -ErrorAction Stop
    if ($observed.ProofId -cne $ProofId -or $observed.RunId -cne $result.run -or
        $observed.SessionId -ne $result.sessionId -or $observed.AnchorTick -ne $collection.AnchorTick -or
        $observed.HostProcess -ne $binding.Host -or $observed.Lifecycle.OriginalProcess -ne $binding.OldProcess -or
        $observed.Lifecycle.ReplacementProcess -ne $binding.NewProcess -or
        $observed.AuthorityJournalSha256 -cne $Reviewed.JournalSha256 -or $observed.Contains('NativeExpiry')) {
        throw 'Independent observations differ from the completed variant binding'
    }
    foreach ($field in 'OriginalProcess','ReplacementProcess','OriginalStartOrder','OriginalExitOrder','ReplacementStartOrder','ReplacementAttemptOrder','OriginalExitKind') {
        if ($null -eq $collection.Lifecycle[$field] -or $observed.Lifecycle[$field] -cne $collection.Lifecycle[$field]) {
            throw "Independent lifecycle differs at $field"
        }
    }
    $observed.NativeExpiry = @{
        Binding=$binding; Claim=$native.Claim
        Journal=@{Header=$records[0]; Rows=@($records[1..($records.Count-2)]); Footer=$records[-1]}
    }
    $null = Assert-LiveRejoinEvidence -Registry $registry -ProofId $ProofId -Evidence $observed
    [ordered]@{
        ProofId=$ProofId; RunId=$result.run; SessionId=$result.sessionId
        EvidenceLayer='independent-rejoin-comparison'; Result='pass'
        ResultSha256=$Reviewed.ResultSha256; LauncherSha256=$result.launcherSha256
        CollectionSha256=$result.variantCollectionSha256; JournalSha256=$Reviewed.JournalSha256
        EvidenceSha256=$Reviewed.EvidenceSha256
    }
}
