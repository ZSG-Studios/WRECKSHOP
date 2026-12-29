# One guarded Cargo invocation, whether the request covers one test or all 32.
function Invoke-DotnetPackTests([object[]] $Tests, [string] $Run) {
    $count = $Tests.Count
    if ($count -notin 1, 32) { throw "Unexpected packer test count $count." }
    # Reuse only this suite's Cargo cache. Logs and test assets belong to the run.
    $target = [IO.Path]::GetFullPath("$data/build/verification/dotnet-pack")
    Assert-ValidationDirectory $target -AllowMissing
    $testAssetsPath = Join-Path $Run 'assets'
    $flags = @('test','--locked','--offline','--color','never','--message-format=json','--package','wreckshop-dotnet-pack',
        '--bin','wreckshop-dotnet-pack','--target',$pin.Target,'--target-dir',$target,'--','--format','pretty')
    if ($count -eq 1) { $flags += '--exact', $Tests[0].Name }
    $log = Join-Path $Run 'cargo.log'
    & "$toolsDirectory/cargo.ps1" @flags 2>&1 | ForEach-Object { [string]$_ } | Set-Content -LiteralPath $log -Encoding utf8
    if ($LASTEXITCODE -isnot [int] -or $LASTEXITCODE -ne 0) { throw "Packer tests exited $LASTEXITCODE. See $log." }

    $lines = [IO.File]::ReadAllLines($log)
    $read = Read-CargoTests $lines
    $headers = @($lines -cmatch '^\s*Running\s+')
    if ($headers.Count -ne 1 -or $read.Binaries.Count -ne 1 -or $read.Binaries[0] -cne 'wreckshop_dotnet_pack' -or
        $headers[0] -cnotmatch '^\s*Running unittests (?:tools[\\/]addons[\\/]dotnet[\\/]pack[\\/])?src[\\/]main\.rs \((.+)\)\s*$') {
        throw "Expected only the packer unit-test harness. See $log."
    }
    $image = [IO.Path]::GetFullPath($Matches[1], $root)
    $relative = [IO.Path]::GetRelativePath("$target/$($pin.Target)/debug", $image).Replace('\','/')
    if ($relative -cnotmatch '\A(?:deps|build/wreckshop-dotnet-pack/[a-f0-9]+/out)/wreckshop_dotnet_pack-[0-9a-f]{16}\.exe\z') {
        throw "Packer harness is outside the selected Windows target. See $log."
    }
    $artifacts = @(foreach ($line in $lines -cmatch '^\{') {
        $item = ConvertFrom-Json -InputObject $line -AsHashtable
        if ($item.reason -ceq 'compiler-artifact' -and $item.profile.test -eq $true -and $item.executable) { $item }
    })
    if ($artifacts.Count -ne 1 -or $artifacts[0].target.name -cne 'wreckshop-dotnet-pack' -or
        ($artifacts[0].target.kind -join ',') -cne 'bin' -or @($artifacts[0].features).Count -or
        [IO.Path]::GetFullPath($artifacts[0].target.src_path, $root) -ine (Join-Path $root 'tools/addons/dotnet/pack/src/main.rs') -or
        [IO.Path]::GetFullPath($artifacts[0].executable, $root) -ine $image) {
        throw "Cargo did not identify the executed packer test binary and source. See $log."
    }
    Assert-ValidationDirectory ([IO.Path]::GetDirectoryName($image))
    $binary = Get-Item -LiteralPath $image -Force -ErrorAction Stop
    if ($binary.PSIsContainer -or !$binary.Length -or ($binary.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Missing or invalid packer binary. See $log."
    }

    $filtered = 32 - $count
    $summaries = @($lines -cmatch '^test result:')
    $last = $lines | Where-Object { $_ -match '\S' } | Select-Object -Last 1
    $block = $read.Blocks[0]
    $rows = @($lines -cmatch '^test .+? \.\.\. ')
    $running = @($lines -cmatch '^running ')
    if ($read.Blocks.Count -ne 1 -or $block.Announced -ne $count -or $block.Total -ne $count -or
        $block.Tests.Count -ne $count -or $block.Filtered -ne $filtered -or
        @($lines -cmatch '^(?:successes|failures):$').Count -or $running.Count -ne 1 -or
        $rows.Count -ne $count -or $summaries.Count -ne 1 -or $last -cne $summaries[0] -or
        $last -cnotmatch "^test result: ok\. $count passed; 0 failed; 0 ignored; 0 measured; $filtered filtered out; finished in \d+(?:\.\d+)?s$") {
        throw "Expected $count packer tests passed, $filtered filtered. See $log."
    }
    $wanted = @($Tests | ForEach-Object { "test $($_.Name) ... ok" })
    $problems = @(Compare-Cases $wanted $rows)
    if ($problems) { throw "Packer rows differ. $($problems -join ', ') See $log." }
    [ordered]@{
        target = $pin.Target; binary = $binary.Name; sha256 = (Get-FileHash -LiteralPath $image).Hash
        passed = $block.Summary.Passed; filtered = $block.Filtered
        cases = @($Tests | Select-Object Id, Name, Source)
    }
}
