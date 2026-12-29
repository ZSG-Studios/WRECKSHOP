#Requires -Version 7.2
# A native suite is one filtered libtest batch. Its result has no authority to
# replace a workspace, test-server, gameplay role or full ABI receipt.
function Select-NativeRustTest([string] $Name, [string] $Source, [string] $Group) {
    $leaf = $Name.Split(':')[-1]
    if ($Name -cnotmatch '\A[a-z0-9_]+(?:::[a-z0-9_]+)+\z' -or
        $leaf.Replace('_','-') -cne $entry.Id -or
        $Source -cnotmatch '\Agame/(?:[a-z0-9_-]+/)+[a-z0-9_]+\.rs\z' -or
        !$Source.EndsWith("/$leaf.rs", [StringComparison]::Ordinal) -or
        !(Test-Path -LiteralPath (Join-Path $root $Source) -PathType Leaf)) {
        throw "Invalid Rust selector or source $Name [$Source]."
    }
    # Some modules expose the original function to the layout inventory and
    # include just the block. Others include the entire attributed function.
    $base, $suffix = $Source -csplit '/cases/', 2
    $owner = if ($suffix.Contains('/')) { $suffix.Split('/')[0] } else { 'mod' }
    $coordinator = [IO.File]::ReadAllText((Join-Path $root "$base/$owner.rs"))
    $caseText = [IO.File]::ReadAllText((Join-Path $root $Source))
    $include = 'include!\(\s*"cases/' + [regex]::Escape($suffix) + '"\s*\)'
    $declaration = '(?m)^\s*fn ' + [regex]::Escape($leaf) + '\(\)\s*\{'
    if ($coordinator -cnotmatch $include -or
        ($caseText -cnotmatch $declaration -and ($caseText -cnotmatch '^\{' -or
            $coordinator -cnotmatch ($declaration + '\s*' + $include)))) {
        throw "Missing native test declaration or included body for $Name [$Source]."
    }
    if ($Role -clike 'trial-*') {
        if ($Group -cne 'supplemental' -or $Name -cin $trial.Cases -or
            ($Role -ceq 'trial-client' -and !$Name.StartsWith('shared::trial::', [StringComparison]::Ordinal)) -or
            ($Role -ceq 'trial-server' -and !$Name.StartsWith('server::live::', [StringComparison]::Ordinal))) {
            throw "Expected a supplemental $Role test outside the pinned role inventory."
        }
    } else {
        $expected = if ($Group -cin 'wreckshop','wreckshop_worker') { $inventory.UnitTests[$Group] }
            else { $inventory[$Group] }
        if ($Name -cnotin $expected -or ($Role -ceq 'worker-trace') -ne ($Group -ceq 'wreckshop_worker') -or
            ($Role -ceq 'client' -and $Group -clike '*Server*') -or
            ($Role -ceq 'server' -and ($Group -ceq 'wreckshop' -or $Group -clike '*Client*'))) {
            throw "$Name is outside the $Role inventory ($Group)."
        }
    }
    [pscustomobject]@{ Id = $entry.Id; File = $entry.File; NativeTest = $Name; NativeSource = $Source }
}

function Confirm-NativeRustBatch([string[]] $Lines, [string[]] $Names, [int] $ExitCode,
    [string] $Package, [string] $Target, [string[]] $Features) {
    $binary = $Package.Replace('-', '_')
    $count = $Names.Count
    $read = Read-CargoTests $Lines
    $summaries = @($Lines -cmatch '^test result:')
    $terminal = $Lines | Where-Object { $_ -match '\S' } | Select-Object -Last 1
    $headers = @($Lines -cmatch '^\s*Running\s+')
    if ($ExitCode -or !$count -or $headers.Count -ne 1 -or
        $read.Binaries.Count -ne 1 -or $read.Binaries[0] -cne $binary -or
        $read.Blocks.Count -ne 1 -or $read.Blocks[0].Announced -ne $count -or $read.Blocks[0].Total -ne $count -or
        @($Lines -cmatch '^(?:successes|failures):$').Count -or @($Lines -cmatch '^test .* \.\.\. ').Count -ne $count -or
        $summaries.Count -ne 1 -or $terminal -cne $summaries[0] -or
        $terminal -cnotmatch "^test result: ok\. $count passed; 0 failed; 0 ignored; 0 measured; \d+ filtered out; finished in \d+(?:\.\d+)?s$") {
        throw "Expected a single successful $binary harness and $count terminal passes (exit $ExitCode)."
    }
    $problems = @(Compare-Cases $Names @($read.Blocks[0].Tests | Where-Object Status -ceq 'ok' | ForEach-Object Name))
    if ($problems.Count) { throw ($problems -join ', ') }
    if ($trial) {
        $image = Confirm-TrialRustOutput $Lines $Names $ExitCode $root $Target $Features
    } else {
        $source = if ($Package -ceq 'wreckshop') { 'game/main.rs' } else { 'game/runtime/addon-worker/src/main.rs' }
        if ($headers[0] -cnotmatch '^\s*Running unittests (.+?) \((.+)\)\s*$') { throw 'Missing Rust test executable.' }
        $image = [IO.Path]::GetFullPath($Matches[2], $root)
        $reported = $Matches[1].Replace('\','/')
        $packageSource = if ($Package -ceq 'wreckshop') { 'main.rs' } else { 'src/main.rs' }
        if ($reported -cnotin $source, $packageSource) { throw "Unexpected test harness source $reported." }
        $relative = [IO.Path]::GetRelativePath($Target, $image).Replace('\','/')
        $leaf = [IO.Path]::GetFileName($image)
        if ($leaf -cnotmatch "^$binary-([a-f0-9]{16})\.exe$" -or
            $relative -cnotin "debug/deps/$leaf", "debug/build/$Package/$($Matches[1])/out/$leaf") {
            throw "Unexpected test executable $image."
        }
        $artifacts = @(foreach ($line in $Lines -cmatch '^\{') {
            $item = ConvertFrom-Json -InputObject $line -AsHashtable
            if ($item.reason -ceq 'compiler-artifact' -and $item.profile.test -eq $true -and $item.executable) { $item }
        })
        if ($artifacts.Count -ne 1 -or $artifacts[0].target.name -cne $Package -or
            ($artifacts[0].target.kind -join ',') -cne 'bin' -or
            [IO.Path]::GetFullPath($artifacts[0].target.src_path, $root) -ine (Join-Path $root $source) -or
            [IO.Path]::GetFullPath($artifacts[0].executable, $root) -ine $image -or
            ($artifacts[0].features -join ',') -cne ($Features -join ',')) {
            throw "Expected one $Package test artifact with the selected source and features."
        }
    }
    $file = Get-Item -LiteralPath $image -Force
    if (!$file.Length -or $file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Missing or linked native test binary $image."
    }
    (Get-FileHash -LiteralPath $image).Hash
}

function Invoke-NativeRustSuite([string] $SuiteRoot, [string] $CaseId, [hashtable] $Inputs,
    [string] $Role, [int] $Count, [string] $MappingSha256) {
    $selector = "native-rust-$Role"
    if ($CaseId) { $selector += "/$CaseId" }
    $source = Join-Path $SuiteRoot 'suite.psd1'
    $previousModules = [Environment]::GetEnvironmentVariable('PSModulePath', 'Process')
    $tools = [IO.Path]::GetFullPath("$PSScriptRoot/../..")
    try {
        if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
            $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process') -or
            $null -eq $Inputs -or @($Inputs.psbase.Keys | Where-Object { $_ -cne 'Offline' }).Count -or
            ($Inputs.ContainsKey('Offline') -and ($Inputs.Offline -isnot [bool] -or !$Inputs.Offline))) {
            throw 'Require primary Windows x64. The only optional input is Offline = $true.'
        }
        . "$tools/tests/suite-runner.ps1"
        $registered = Read-RegisteredSuite $SuiteRoot
        $plan = Resolve-SuiteSelection @($registered) @($selector)
        if ($registered.Cases.Count -ne $Count) { throw "Expected $Count registered cases." }
        . "$tools/discovery.ps1"
        # Pin each ordered id, selector, group and source, including supplemental
        # filters outside expected.psd1. Unselected case scripts are read as text.
        $bindings = foreach ($adapter in $registered.Cases) {
            if ($adapter.File -cne (Join-Path $SuiteRoot "cases/$($adapter.Id).ps1")) { throw 'Displaced case file.' }
            "$($adapter.Id)=$([IO.File]::ReadAllText($adapter.File).TrimEnd())"
        }
        if ((Get-TextHash ($bindings -join [char]10)) -cne $MappingSha256) {
            throw "The ordered $Role Rust case bindings differ from the reviewed inventory."
        }
        . "$tools/workspace.ps1"
        Assert-ValidationMain
        . "$tools/windows/toolchain.ps1"
        . "$tools/live/roles.ps1"
        $inventory = Get-Inventory
        $target = Join-Path $data 'build'
        $package = 'wreckshop'
        $trial = $null
        $inputPaths = @(Get-WorkspaceInputs) + @('tools/tests/suite-registry.ps1','tools/tests/suite-runner.ps1',
            'tools/live/roles.ps1','tools/tests/suites/native-rust.ps1',"tools/tests/suites/$($plan.Name)")
        if ($Role -clike 'trial-*') {
            . "$PSScriptRoot/launch-trial-rust/harness.ps1"
            $inputPaths += 'tools/tests/suites/launch-trial-rust/harness.ps1'
            $trial = Get-TrialRustSelection ($Role.Substring(6)) $true $inventory $target
            $target = $trial.Target
            $features = $trial.Features
            $arguments = $trial.Arguments
        } else {
            if ($Role -ceq 'worker-trace') { $package = 'wreckshop-worker' }
            $arguments = @('test','--locked','--offline','--profile','dev','--color','never','--message-format=json',
                '-p',$package,'--bin',$package)
            $features = @()
            if ($package -ceq 'wreckshop') {
                $features = @($Role)
                $arguments += '--no-default-features','--features',$Role
            }
            $arguments += '--','--exact'
        }
        $cases = [ordered]@{}
        foreach ($entry in $plan.Cases) {
            $source = $entry.File
            $case = & $source
            if (!$?) { throw 'Rust adapter failed.' }
            if ($case -isnot [pscustomobject] -or $case.Id -cne $entry.Id -or $case.File -cne $source -or
                !$case.NativeTest -or $cases.Contains($case.NativeTest)) { throw 'Missing or repeated native selector.' }
            $cases.Add($case.NativeTest, $case)
        }
        $names = @($cases.Keys)
        $arguments += @('--test-threads=1') + $names
        $directory = New-VerificationRun -Area testing -DataRoot $data
        $progress = Get-Variable -Name verificationProgress -ValueOnly -ErrorAction Ignore
        if ($progress -isnot [hashtable] -or $progress.Root -cne $plan.Root -or $progress.CaseId -cne $plan.CaseId) {
            $progress = $null
        } else { $progress.Scratch = [IO.Path]::GetFileName($directory) }
        $source = Join-Path $directory 'selection.json'
        $cases.Values | ConvertTo-Json -Depth 4 -AsArray | Set-Content -LiteralPath $source
        $testAssetsPath = Join-Path $directory 'assets'
        $before = Get-InputHashes $root $inputPaths
        $log = Join-Path $directory 'test.log'
        Write-Host "$selector [$source] Cargo output $log"
        $execution = @{ ExitCode = $null }
        Invoke-InWorkspace -TestAssets {
            Assert-LiveRoleTarget
            Invoke-Cargo "$rust/bin/cargo.exe" $arguments 2>&1 | ForEach-Object { [string]$_ } |
                Set-Content -LiteralPath $log -Encoding utf8
            $execution.ExitCode = $LASTEXITCODE
        }
        $lines = @(Get-Content -LiteralPath $log)
        if ($execution.ExitCode -isnot [int]) { throw 'Missing Cargo exit code.' }
        try {
            $hash = Confirm-NativeRustBatch $lines $names $execution.ExitCode $package $target $features
            $state = Get-ResultState $root $before $inputPaths
            if ($state -cne 'current') { throw "Native inputs are $state." }
        } catch {
            $missing = @(foreach ($case in $cases.Values) {
                $pattern = '^test ' + [regex]::Escape($case.NativeTest) + '(?: - should panic)? \.\.\. ok$'
                if (@($lines -cmatch $pattern).Count -ne 1) { "$($plan.Name)/$($case.Id) [$($case.NativeSource)]" }
            })
            throw "$($_.Exception.Message) $($missing -join ', ') See $log"
        }
        $rows = @(foreach ($case in $cases.Values) {
            $output = (New-Item -Path $directory -Name $case.Id -ItemType Directory).FullName
            $row = [pscustomobject]@{
                Id = $case.Id; File = $case.File; Result = 'pass'; NativeTest = $case.NativeTest
                NativeSource = $case.NativeSource; HarnessSha256 = $hash
            }
            $row | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $output 'result.json')
            if ($progress) { $progress.Observed.Add($case.Id) }
            $row
        })
        $result = [pscustomobject]@{
            Suite = $plan.Name; Scope = if ($CaseId) { 'case' } else { 'suite' }
            Result = 'pass'; Cases = $rows
        }
        Assert-SuiteResult $plan $result
        $result
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
    catch { throw "$selector [$source] $($_.Exception.Message)" }
    finally { [Environment]::SetEnvironmentVariable('PSModulePath', ($previousModules ?? [NullString]::Value), 'Process') }
}
