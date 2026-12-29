function New-RunId([DateTime] $StartedAt, [string[]] $Subjects, [string] $Label) {
    $timestamp = $StartedAt.ToUniversalTime().ToString('yyyy-MM-dd_HH-mm-ss', [Globalization.CultureInfo]::InvariantCulture)
    $sequence = 0
    do {
        $sequence++
        $candidate = $timestamp
        if ($sequence -gt 1) { $candidate += '_{0:D2}' -f $sequence }
        if ($Label) { $candidate += "-$Label" }
        $existing = foreach ($tree in 'logs','testing','validation') {
            foreach ($subject in $Subjects) {
                if (Test-Path -LiteralPath "$data/$tree/$subject/$candidate") { $true }
            }
        }
    } while ($existing -or !(Request-RunName $candidate))
    return $candidate
}

# Creating the claim file fails if it exists, so two launches can never share a name.
function Request-RunName([string] $Name) {
    $claims = "$data/tmp/run-claims"
    [void][IO.Directory]::CreateDirectory($claims)
    try {
        [IO.File]::Open("$claims/$Name", [IO.FileMode]::CreateNew).Dispose()
        return $true
    } catch [IO.IOException] {
        if (Test-Path -LiteralPath "$claims/$Name") { return $false }
        throw
    }
}

# Tells two dirty trees apart: staged and unstaged changes plus untracked files.
function Get-DiffIdentity([string] $Root) {
    $encoding = [Console]::OutputEncoding
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    try {
        $text = @(git -C $Root --no-optional-locks diff HEAD --binary --no-ext-diff) -join "`n"
        if ($LASTEXITCODE) { throw "git diff failed in $Root" }
        # HEAD to working tree alone loses staged edits undone only on disk.
        $index = @(git -C $Root --no-optional-locks diff --cached --raw --no-abbrev --no-renames --no-ext-diff HEAD --)
        if ($LASTEXITCODE) { throw "git diff --cached failed in $Root" }
        if ($index.Count) { $text += "`0index`0" + ($index -join "`n") }
        $names = @(git -C $Root ls-files -z --others --exclude-standard) -join "`n"
        if ($LASTEXITCODE) { throw "git ls-files failed in $Root" }
    } finally { [Console]::OutputEncoding = $encoding }
    foreach ($file in $names.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries)) {
        $text += "`n$file $((Get-FileHash -LiteralPath "$Root/$file").Hash)"
    }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}

# A value that cannot be read is reported as 'missing: <reason>', never as empty.
function Get-ToolVersion([string] $Tool, [string[]] $Arguments) {
    $name = [IO.Path]::GetFileName($Tool)
    if (!(Test-Path -LiteralPath $Tool -PathType Leaf)) { return "missing: $name is not installed" }
    # Asking a Rust program for its version starts it.
    if ($IsWindows -and $rust -and $Tool.StartsWith("$rust/")) { Assert-RecordedCompiler }
    try { $text = (& $Tool @Arguments 2>&1 | Out-String).Trim() }
    catch { return "missing: $name did not run: $($_.Exception.Message)" }
    if ($LASTEXITCODE -or !$text) { return "missing: $name did not report a version" }
    return $text.Split("`n")[0].Trim()
}

function Get-ArtifactHash([string] $Path) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { return 'missing: not built' }
    return (Get-FileHash -LiteralPath $Path).Hash
}

# Volume free space, sampled while the launcher runs. Other processes count too.
function Start-DiskSampler([string] $Path) {
    $volume = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Path))
    $free = [IO.DriveInfo]::new($volume).AvailableFreeSpace
    $state = [hashtable]::Synchronized(@{ volume = $volume; start = $free; low = $free; stop = $false })
    $job = Start-ThreadJob -ArgumentList $state -ScriptBlock {
        param($state)
        while (!$state.stop) {
            $now = [IO.DriveInfo]::new($state.volume).AvailableFreeSpace
            if ($now -lt $state.low) { $state.low = $now }
            Start-Sleep -Milliseconds 500
        }
    }
    return @{ State = $state; Job = $job }
}

function Get-RunPaths([string] $Subject) {
    $suffix = "$Subject/$runId"
    return @{
        logs = "$data/logs/$suffix"
        testing = "$data/testing/$suffix"
        validation = "$data/validation/$suffix"
    }
}

function New-RunReceipt([string] $Subject, [string[]] $Invocation) {
    return [ordered]@{
        subject = $Subject
        run = $runId
        startedAt = $startedAt.ToString('o')
        source = $sourceIdentity
        platform = [Runtime.InteropServices.RuntimeInformation]::RuntimeIdentifier
        command = $Invocation
        exitCode = $null
        result = 'interrupted'
        logs = @()
        skipped = @()
        build = [ordered]@{
            compiler = 'missing: not recorded'
            linker = 'missing: not recorded'
            target = $sourceIdentity.target
            hostOs = $sourceIdentity.hostOs
            role = 'missing: not recorded'
            features = $sourceIdentity.features
            artifacts = 'missing: not recorded'
        }
        # Build fields a passing result cannot lack.
        required = @()
    }
}

function Get-RunRelativePath([string] $From, [string] $To) {
    return [IO.Path]::GetRelativePath($From, $To).Replace('\', '/')
}

function Write-RunReceipt($RunPaths, $Receipt) {
    [void][IO.Directory]::CreateDirectory($RunPaths.validation)
    if ($Receipt.result -in 'pass', 'listed' -and (
            ($Receipt.exitCode -isnot [int] -and $Receipt.exitCode -isnot [long]) -or $Receipt.exitCode -ne 0)) {
        $Receipt.result = 'fail'
        $Receipt.error = 'Successful receipt requires an integer exit code of zero.'
    }
    # Native tools can report an interrupt as SIGINT or Windows STATUS_CONTROL_C_EXIT.
    if ($Receipt.result -eq 'fail' -and $Receipt.exitCode -in 130,-1073741510) {
        $Receipt.result = 'interrupted'
    }
    $finished = [DateTime]::UtcNow
    $Receipt.finishedAt = $finished.ToString('o')
    $Receipt.durationSeconds = [math]::Round(($finished - [DateTime]::Parse($Receipt.startedAt).ToUniversalTime()).TotalSeconds, 3)
    $Receipt.freeBytesAfter = [IO.DriveInfo]::new([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($RunPaths.validation))).AvailableFreeSpace
    $Receipt.peakVolumeBytesAdded = 'missing: not sampled'
    if ($diskSampler) {
        $now = [IO.DriveInfo]::new($diskSampler.State.volume).AvailableFreeSpace
        $Receipt.peakVolumeBytesAdded = [math]::Max([long]0, $diskSampler.State.start - [math]::Min($now, $diskSampler.State.low))
    }
    $missing = @('subject', 'run', 'startedAt', 'source', 'platform', 'command' | Where-Object { !$Receipt[$_] })
    foreach ($field in $Receipt.required) {
        $value = $Receipt.build[$field]
        $values = @(if ($value -is [Collections.IDictionary]) { $value.Values } else { $value })
        if (!$values.Count -or @($values | Where-Object { !$_ -or "$_".StartsWith('missing:') }).Count) {
            $missing += "build.$field"
        }
    }
    if ($Receipt.result -in 'pass', 'listed' -and $missing) {
        $Receipt.result = 'fail'
        $Receipt.error = "Receipt lacks a required field: $($missing -join ', ')"
    }
    # A step can succeed before a later check fails the run or a cancel stops it.
    if ($Receipt.result -notin 'pass', 'listed' -and $Receipt.exitCode -eq 0) { $Receipt.exitCode = 1 }
    if (Test-Path -LiteralPath $RunPaths.logs -PathType Container) {
        $receiptLogs = @(Get-ChildItem -LiteralPath $RunPaths.logs -Filter '*.log' -File)
        # Replacement streams retain the worker.log stem but no longer end in .log.
        $receiptLogs += @(Get-ChildItem -LiteralPath $RunPaths.logs -Filter 'worker.log.incarnation-*' -File |
            Where-Object { $_.Name -cmatch '\Aworker\.log\.incarnation-[1-9][0-9]*\z' -and
                $_.FullName -notin $receiptLogs.FullName })
        $Receipt.logs = @($receiptLogs |
            ForEach-Object { Get-RunRelativePath $RunPaths.validation $_.FullName })
    }
    if (Test-Path -LiteralPath $RunPaths.testing -PathType Container) {
        $Receipt.testing = Get-RunRelativePath $RunPaths.validation $RunPaths.testing
    }
    # Written beside the receipt and renamed over it, so a stopped run cannot cut one off.
    $final = "$($RunPaths.validation)/result.json"
    $Receipt | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$final.tmp" -Encoding utf8
    [IO.File]::Move("$final.tmp", $final, $true)
}
