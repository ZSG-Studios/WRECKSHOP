# Each helper owns its environment. Claims are per run and per selected case.
. "$toolsDirectory/windows/toolchain.ps1"
. "$toolsDirectory/windows/target.ps1"
. "$toolsDirectory/windows/archives.ps1"
. "$PSScriptRoot/fixtures.ps1"
. "$PSScriptRoot/rust-starts.ps1"

$files = @(git -C $root ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -or !$files) { throw 'Cannot list the source files.' }
# A removed tool remains in the index until the owner stages its deletion.
# Inspect the working tree, just as we do for new and edited tools.
$deleted = @(git -C $root ls-files --deleted -- tools)
if ($LASTEXITCODE) { throw 'Cannot list removed tools.' }
if ($deleted) { $files = @($files | Where-Object { $_ -cnotin $deleted }) }
$subset = @($files | Where-Object { $_ -like 'tools/*' -or $_ -like '.cargo/*' })

function Invoke-TargetCase($Entry) {
    $name = $Entry.Id
    $verdict = 'fail'
    $lines = try { & $Entry.File "$Work/$name"; $verdict = 'pass' } catch { $_.Exception.Message }
    [IO.File]::WriteAllLines("$Work/results/$name.partial", [string[]]@($lines))
    [IO.File]::Move("$Work/results/$name.partial", "$Work/results/$name.$verdict")
}

foreach ($entry in $selected | Sort-Object { $_.Id -notmatch '^(installed|engine)-' } -Stable) {
    $claim = Join-Path $Work "taken/$($entry.Id)"
    try { [IO.File]::Open($claim, 'CreateNew').Dispose() }
    catch [IO.IOException] {
        if (!(Test-Path -LiteralPath $claim -PathType Leaf)) { throw }
        continue
    }
    Invoke-TargetCase $entry
}
