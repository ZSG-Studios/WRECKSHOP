# Each selector must agree with the exact role inventory before Cargo starts.
function Select-TrialRustTest([string] $Role, [string] $Name) {
    if ($Role -cne $expectedRole -or $Name -cne $expectedTest) {
        throw "Expected $expectedRole/$expectedTest, received $Role/$Name."
    }
    $Name
}

# Rust module names remain stable when a test body moves to an include! file.
# Keep both the exact libtest selector and its actual source in diagnostics.
function Get-TrialRustSource([string] $Root, [string] $Name) {
    $separator = $Name.LastIndexOf('::', [StringComparison]::Ordinal)
    $module = $Name.Substring(0, $separator) -creplace '::tests$', ''
    $functionName = $Name.Substring($separator + 2)
    $relative = switch -CaseSensitive -Regex ($module) {
        '^runtime::launch::(gameplay|gameplay_entry)$' { "game/runtime/launch/$($Matches[1]).rs" }
        '^runtime::launch::gameplay_entry::(files|fixture|native|wire)$' { "game/runtime/launch/gameplay_$($Matches[1]).rs" }
        '^shared::networking::gameplay$' { 'game/shared/networking/gameplay.rs' }
        '^shared::trial::(application|gameplay_input|trial_ledger)$' { "game/shared/trial/cases/$($Matches[1])/$functionName.rs" }
        '^client::play::input::receipt_tests$' { 'game/client/play/input.rs' }
        '^server::live::observations::trial_writer_tests$' { 'game/server/live/observations.rs' }
        '^server::live::(gameplay|trial_application)$' { "game/server/live/cases/$($Matches[1])/$functionName.rs" }
        '^server::authority::trial_observer$' { "game/server/authority/cases/trial_observer_tests/$functionName.rs" }
        default { throw "No source mapping for $Name." }
    }
    $file = Join-Path $Root $relative
    $declaration = [IO.File]::ReadAllText($file)
    if ($declaration -cnotmatch ("\bfn\s+" + [regex]::Escape($functionName) + "\s*\(")) {
        throw "Missing $Name in $relative."
    }
    if ($module -ceq 'server::live::observations::trial_writer_tests') {
        $body = "cases/observations/$functionName.rs"
        $relative = "game/server/live/$body"
        if (!$declaration.Contains('include!("' + $body + '")') -or
            !(Test-Path -LiteralPath (Join-Path $Root $relative) -PathType Leaf)) {
            throw "Missing $Name body in $relative."
        }
    }
    $relative
}

function Get-TrialRustSelection([string] $Role, [bool] $Offline, $Inventory, [string] $BuildRoot) {
    if (!$Offline -or $Role -cnotin 'client', 'server', 'incompatible-client') {
        throw 'Use offline test-live-trial-rust with an exact selected role.'
    }
    $contract = switch -CaseSensitive ($Role) {
        'client' { @{ Features = 'client,gameplay-trial'; Count = 25; Sha256 = 'CC3C212538534A79067AD4516897EBDA57453F88CDE3A9BCC57F1127A027BE30' } }
        'server' { @{ Features = 'server,gameplay-trial'; Count = 46; Sha256 = '159C1C1EABAEF6B6029DFAF3E8DE7B6FACD065A7945B2BBFE1FC12067766E190' } }
        'incompatible-client' { @{ Features = 'test-incompatible-client,gameplay-trial'; Count = 25; Sha256 = 'CC3C212538534A79067AD4516897EBDA57453F88CDE3A9BCC57F1127A027BE30' } }
    }
    if ($Inventory.TrialRustUnitTests -isnot [hashtable] -or !$Inventory.TrialRustUnitTests.ContainsKey($Role)) {
        throw "Missing gameplay trial test inventory for $Role."
    }
    $cases = @($Inventory.TrialRustUnitTests[$Role])
    if ($cases.Count -ne $contract.Count -or @($cases | Sort-Object -Unique -CaseSensitive).Count -ne $cases.Count -or
        @($cases | Where-Object { $_ -isnot [string] -or $_ -cnotmatch '\A[A-Za-z0-9_]+(?:::[A-Za-z0-9_]+)+\z' }).Count) {
        throw "Incomplete or duplicate gameplay trial test inventory for $Role."
    }
    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($cases -join [char]10)))
    if ($digest -cne $contract.Sha256) { throw "Gameplay trial test inventory differs for $Role." }
    $target = Join-Path $BuildRoot "live/gameplay-trial/targets/$Role"
    [ordered]@{
        Cases = $cases
        Target = $target
        Features = if ($Role -ceq 'incompatible-client') { @('client', 'gameplay-trial', 'test-incompatible-client') } else { @($contract.Features -split ',') }
        Arguments = @('test', '--locked', '--offline', '--profile', 'dev', '--color', 'never', '--message-format=json',
            '-p', 'wreckshop', '--bin', 'wreckshop', '--no-default-features', '--features', $contract.Features,
            '--target-dir', $target, '--', '--exact')
    }
}

function Confirm-TrialRustOutput(
    [string[]] $Lines, [string[]] $Cases, [int] $ExitCode,
    [string] $RepositoryRoot, [string] $Target, [string[]] $Features
) {
    if ($ExitCode) { throw "Selected Rust test command exited $ExitCode." }
    $headers = @($Lines | Where-Object { $_ -cmatch '^\s*Running\s+' })
    if ($headers.Count -ne 1 -or
        $headers[0] -cnotmatch '^\s*Running unittests (?:game[\\/])?main\.rs \((?<binary>[^()]+)\)\s*$') {
        throw 'Expected exactly one wreckshop unit test harness header.'
    }
    $image = [IO.Path]::GetFullPath($Matches.binary, $RepositoryRoot)
    $leaf = Split-Path -Leaf $image
    $deps = [IO.Path]::GetFullPath((Join-Path $Target 'debug/deps'), $RepositoryRoot)
    $roleBuild = [IO.Path]::GetFullPath((Join-Path $Target 'debug/build/wreckshop'), $RepositoryRoot)
    $sharedBuild = [IO.Path]::GetFullPath((Join-Path $RepositoryRoot '.data/build/debug/build/wreckshop'), $RepositoryRoot)
    $parent = Split-Path -Parent $image
    $roleUnit = [IO.Path]::GetRelativePath($roleBuild, $parent).Replace('\', '/')
    $sharedUnit = [IO.Path]::GetRelativePath($sharedBuild, $parent).Replace('\', '/')
    if ($leaf -cnotmatch '\Awreckshop-(?<unit>[0-9a-f]+)\.exe\z' -or
        ($parent -ine $deps -and $roleUnit -cne "$($Matches.unit)/out" -and $sharedUnit -cne "$($Matches.unit)/out")) {
        throw 'Selected Rust test harness does not belong to the declared Cargo outputs.'
    }
    $artifacts = @(foreach ($line in $Lines) {
        if (!$line.StartsWith('{', [StringComparison]::Ordinal)) { continue }
        $entry = ConvertFrom-Json -InputObject $line -AsHashtable
        if ($entry.reason -ceq 'compiler-artifact' -and $entry.profile.test -eq $true -and $entry.executable) { $entry }
    })
    if ($artifacts.Count -ne 1 -or $artifacts[0].target.name -cne 'wreckshop' -or
        ($artifacts[0].target.kind -join '|') -cne 'bin' -or
        [IO.Path]::GetFullPath($artifacts[0].target.src_path, $RepositoryRoot) -ine [IO.Path]::GetFullPath('game/main.rs', $RepositoryRoot) -or
        [IO.Path]::GetFullPath($artifacts[0].executable, $RepositoryRoot) -ine $image -or
        (($artifacts[0].features | Sort-Object -CaseSensitive) -join '|') -cne (($Features | Sort-Object -CaseSensitive) -join '|')) {
        throw 'Cargo artifact does not match the selected Rust harness and role features.'
    }
    $count = $Cases.Count
    $running = @($Lines | Where-Object { $_ -cmatch '^running ' })
    $expectedRunning = if ($count -eq 1) { 'running 1 test' } else { "running $count tests" }
    if ($running.Count -ne 1 -or $running[0] -cne $expectedRunning) {
        throw 'Selected Rust test running count differs.'
    }
    $rows = @($Lines | Where-Object { $_ -cmatch '^test .* \.\.\. ' })
    if ($rows.Count -ne $count) { throw 'Selected Rust test output count differs.' }
    $observed = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($row in $rows) {
        if ($row -cnotmatch '^test ([A-Za-z0-9_:]+) \.\.\. ok$' -or
            $Matches[1] -cnotin $Cases -or !$observed.Add($Matches[1])) {
            throw 'Selected Rust test output contains a skipped, duplicate or unexpected test.'
        }
    }
    $summary = @($Lines | Where-Object { $_ -cmatch '^test result:' })
    if ($summary.Count -ne 1 -or $summary[0] -cnotmatch "^test result: ok\. $count passed; 0 failed; 0 ignored; 0 measured; \d+ filtered out(?:; .*)?$") {
        throw 'Selected Rust test terminal summary differs.'
    }
    $headerIndex = [array]::IndexOf($Lines, $headers[0])
    $runningIndex = [array]::IndexOf($Lines, $running[0])
    $summaryIndex = [array]::IndexOf($Lines, $summary[0])
    if ($headerIndex -ge $runningIndex -or $runningIndex -ge [array]::IndexOf($Lines, $rows[0]) -or
        [array]::IndexOf($Lines, $rows[-1]) -ge $summaryIndex) {
        throw 'Selected Rust test receipt is out of order.'
    }
    $image
}

function Invoke-TrialRustBatch([string] $Role, $Selection) {
    $lines = @(Invoke-InWorkspace -TestAssets {
        Assert-LiveRoleTarget
        # The workspace clears inherited Cargo settings. Share only the trusted per-unit build root.
        $previousBuildDir = [Environment]::GetEnvironmentVariable('CARGO_BUILD_BUILD_DIR', 'Process')
        try {
            $env:CARGO_BUILD_BUILD_DIR = $buildRoot
            Invoke-Cargo "$rust/bin/cargo.exe" ($selection.Arguments + $selection.Cases) 2>&1 |
                ForEach-Object { [string]$_ }
        } finally {
            [Environment]::SetEnvironmentVariable('CARGO_BUILD_BUILD_DIR', ($previousBuildDir ?? [NullString]::Value), 'Process')
        }
    })
    $exitCode = $global:LASTEXITCODE
    if ($exitCode -isnot [int]) { throw 'Selected Rust test command returned no exit code.' }
    $lines
    if ($exitCode) {
        $failed = foreach ($line in $lines) {
            if ($line -cmatch '^test ([A-Za-z0-9_:]+) \.\.\. FAILED$') {
                $entry = $Selection.Sources[$Matches[1]]
                if ($entry) { "launch-trial-rust/$($entry.Id) [$($entry.File)] $($entry.NativeSource) $($entry.NativeTest)" }
            }
        }
        if ($failed) { throw "Selected Rust test command exited $exitCode. $($failed -join ', ')" }
    }
    $image = Confirm-TrialRustOutput $lines $selection.Cases $exitCode $repo $selection.Target $selection.Features
    $file = Get-Item -LiteralPath $image -Force
    if ($file.PSIsContainer -or !$file.Length) { throw 'Selected Rust harness artifact is missing or empty.' }
    "Selected Rust test image SHA-256 $((Get-FileHash -LiteralPath $image).Hash)"
    "Passed $($selection.Cases.Count) exact $Role gameplay-trial Rust tests."
}
