#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-CacheFixture $CaseRoot 'launcher' {
    param($copy)
    Add-Content -LiteralPath "$copy/tools/addons/direct.ps1" -Value @'
function Build-DirectGuest([string] $Id, [string] $OutputPath) {
    [IO.File]::WriteAllText($OutputPath, 'replacement')
}
'@
    Add-Content -LiteralPath "$copy/tools/runs.ps1" -Value @'
function Get-ToolVersion([string] $Tool) {
    if ([IO.Path]::GetFileName($Tool) -cin 'rustc.exe','wasm-ld.exe') { 'missing: stub has no tool' }
    else { 'stub 1.0' }
}
'@
    foreach ($language in 'rust', 'c') {
        $field = if ($language -ceq 'rust') { 'compiler' } else { 'linker' }
        $subject = "addons/$language/movement"
        $export = "$copy/.data/exports/$subject/addon.wasm"
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $export))
        [IO.File]::WriteAllText($export, 'prior')
        $run = Invoke-Launcher $copy $subject @('addons', '-Language', $language, '-Offline')
        if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or $run.Receipt.exitCode -eq 0 -or
            $run.Receipt.error -cne "Receipt lacks a required field: build.$field" -or
            $run.Receipt.build.$field -cne 'missing: stub has no tool' -or
            (Test-Path -LiteralPath "$copy/.data/build/$subject/addon.wasm") -or
            [IO.File]::ReadAllText($export) -cne 'prior') {
            throw "Missing $field for $language did not preserve the prior export. $(Format-Run $run)"
        }
    }
}
