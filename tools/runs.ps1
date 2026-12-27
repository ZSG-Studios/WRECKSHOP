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
    $text = git -C $Root --no-optional-locks diff HEAD --binary --no-ext-diff | Out-String
    foreach ($file in git -C $Root ls-files --others --exclude-standard) {
        $text += "$file $((Get-FileHash -LiteralPath "$Root/$file").Hash)`n"
    }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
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
    }
}

function Get-RunRelativePath([string] $From, [string] $To) {
    return [IO.Path]::GetRelativePath($From, $To).Replace('\', '/')
}

function Write-RunReceipt($RunPaths, $Receipt) {
    [void][IO.Directory]::CreateDirectory($RunPaths.validation)
    # Native tools can report an interrupt as SIGINT or Windows STATUS_CONTROL_C_EXIT.
    if ($Receipt.result -eq 'fail' -and $Receipt.exitCode -in 130,-1073741510) {
        $Receipt.result = 'interrupted'
    }
    $finished = [DateTime]::UtcNow
    $Receipt.finishedAt = $finished.ToString('o')
    $Receipt.durationSeconds = [math]::Round(($finished - [DateTime]::Parse($Receipt.startedAt).ToUniversalTime()).TotalSeconds, 3)
    $Receipt.freeBytesAfter = [IO.DriveInfo]::new([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($RunPaths.validation))).AvailableFreeSpace
    $missing = @('subject', 'run', 'startedAt', 'source', 'platform', 'command' | Where-Object { !$Receipt[$_] })
    if ($Receipt.result -eq 'pass' -and ($missing -or $null -eq $Receipt.exitCode)) {
        $Receipt.result = 'fail'
        $Receipt.error = "Receipt lacks a required field: $($missing -join ', ')"
    }
    if (Test-Path -LiteralPath $RunPaths.logs -PathType Container) {
        $Receipt.logs = @(Get-ChildItem -LiteralPath $RunPaths.logs -Filter '*.log' -File |
            ForEach-Object { Get-RunRelativePath $RunPaths.validation $_.FullName })
    }
    if (Test-Path -LiteralPath $RunPaths.testing -PathType Container) {
        $Receipt.testing = Get-RunRelativePath $RunPaths.validation $RunPaths.testing
    }
    $Receipt | ConvertTo-Json -Depth 8 |
        Set-Content -LiteralPath "$($RunPaths.validation)/result.json" -Encoding utf8
}
