. "$PSScriptRoot/direct.ps1"
. "$PSScriptRoot/scripts.ps1"
. "$PSScriptRoot/dotnet/build.ps1"

# Input hashes include the runtime sources, corresponding builder and pinned tool versions.
function Get-RuntimeModule([string] $Profile) {
    $work = "$build/runtimes/$Profile"
    $module = "$exports/runtimes/$Profile.wasm"
    $stamp = "$work/receipt.json"
    $inputs = @("$root/tools/windows/packages.psd1", "$PSScriptRoot/build.ps1")
    if ($Profile -eq 'dotnet') {
        $inputs += (Get-ChildItem -File -LiteralPath "$PSScriptRoot/dotnet", "$wasm/runtimes/dotnet").FullName
    } else {
        $inputs += "$PSScriptRoot/scripts.ps1", "$wasm/abi/abi.h"
        $inputs += (Get-ChildItem -File -LiteralPath "$wasm/runtimes/$Profile" -Filter 'adapter.*').FullName
    }
    $key = ((Get-FileHash -LiteralPath ($inputs | Sort-Object)).Hash -join '')
    if (!$Rebuild -and (Test-Path -LiteralPath $stamp) -and (Test-Path -LiteralPath $module)) {
        $old = Get-Content -LiteralPath $stamp -Raw | ConvertFrom-Json
        if ($old.inputs -eq $key -and $old.module -eq (Get-FileHash -LiteralPath $module).Hash) {
            Write-Host "Reusing $Profile.wasm"
            return $module
        }
    }
    Write-Host "Compiling $Profile.wasm"
    [void][IO.Directory]::CreateDirectory($work)
    [void][IO.Directory]::CreateDirectory("$exports/runtimes")
    $staged = "$work/$([guid]::NewGuid().ToString('N')).wasm"
    Push-Location -LiteralPath $work
    try {
        if ($Profile -eq 'dotnet') { Build-ManagedRuntime $staged }
        else { Build-ScriptRuntime $Profile $staged }
        [IO.File]::Move($staged, $module, $true)
        @{ inputs = $key; module = (Get-FileHash -LiteralPath $module).Hash } |
            ConvertTo-Json | Set-Content -LiteralPath $stamp -Encoding utf8
        return $module
    } finally { Pop-Location }
}

function Build-Addons {
    param([object[]] $Targets, [switch] $Verify, [switch] $Rebuild)
    $wasm = "$root/game/wasm"
    $build = "$data/build/addons"
    $exports = "$data/exports/addons"
    $reports = "$data/validation/addons"
    $worker = "$data/build/debug/wreckshop-worker.exe"
    $runtimes = @{}
    foreach ($target in $Targets) {
        $id = $target.Id
        $profile = $target.Profile
        $work = "$build/$id"
        $file = if ($profile -eq 'direct') { 'addon.wasm' } else { $target.File }
        $staged = "$work/$file"
        $destination = "$exports/$id/$file"
        foreach ($dir in $work, "$exports/$id", $reports) {
            [void][IO.Directory]::CreateDirectory($dir)
        }
        Write-Host "Building $($target.Name)"
        Push-Location -LiteralPath $work
        try {
            if ($profile -eq 'direct') {
                Build-DirectGuest $id $staged
                $fixtureArgs = @('--check-addon', $profile, $staged)
                $module = $staged
            } else {
                if (!$runtimes.ContainsKey($profile)) { $runtimes[$profile] = Get-RuntimeModule $profile }
                $module = $runtimes[$profile]
                if ($profile -eq 'dotnet') { Build-ManagedPayload $staged }
                else { Build-ScriptPayload $id $staged }
                $fixtureArgs = @('--check-addon', $profile, $module, $staged)
            }
            if ($Verify) {
                Invoke-Compiler $worker @fixtureArgs
                $receipt = [ordered]@{
                    language = $id; runtime = $profile; abi = 2; result = 'pass'
                    moduleSha256 = (Get-FileHash -LiteralPath $module).Hash
                    artifactSha256 = (Get-FileHash -LiteralPath $staged).Hash
                    checkedAt = [DateTime]::UtcNow.ToString('o')
                }
            }
            [IO.File]::Move($staged, $destination, $true)
            if ($Verify) {
                $receipt | ConvertTo-Json | Set-Content -LiteralPath "$reports/$id.json" -Encoding utf8
            }
        } finally { Pop-Location }
    }
    $verb = if ($Verify) { 'Verified' } else { 'Built' }
    Write-Host "$verb $($Targets.Count) addon(s) in .data/exports/addons."
}
