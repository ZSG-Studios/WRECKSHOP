# The registered runner owns CaseRoot. Only its private synthetic repository may
# acquire an index, a stand-in Cargo launcher, or edited copies of build inputs.
function Invoke-CacheFixture([string] $CaseRoot, [string] $Kind, [scriptblock] $Control) {
    Assert-ValidationDirectory $CaseRoot
    $root = $cacheCheckout
    $discoveryFixture = $CaseRoot
    $saved = @{}
    try {
        foreach ($key in 'GIT_DIR','GIT_WORK_TREE','GIT_INDEX_FILE','GIT_COMMON_DIR','GIT_OBJECT_DIRECTORY',
                'GIT_CONFIG_GLOBAL','GIT_CONFIG_NOSYSTEM') {
            $saved[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
            [Environment]::SetEnvironmentVariable($key, [NullString]::Value, 'Process')
        }
        $env:GIT_CONFIG_GLOBAL = Join-Path $CaseRoot 'gitconfig'
        $env:GIT_CONFIG_NOSYSTEM = '1'
        Set-Content -LiteralPath $env:GIT_CONFIG_GLOBAL -Value @('[core]', 'autocrlf = false', 'longpaths = true')
        [string[]] $sources = switch ($Kind) {
            'index' { 'README.md' }
            'runtime' {
                'Cargo.toml', 'Cargo.lock', '.cargo', 'tools/workspace.ps1', 'tools/addons',
                'tools/windows/packages.psd1', 'tools/windows/rust.psd1', 'sdk/abi', 'sdk/runtimes'
            }
            'guest' { Get-CaseInputs 'addons/rust/movement' | Where-Object { $_ -cnotlike 'engine/*' } }
            'launcher' {
                '.gitignore', 'Cargo.toml', 'Cargo.lock', '.cargo', 'README.md', 'xmake.lua',
                'markdowns/plan/delivery.md', 'game', 'addons', 'experiences', 'sdk', 'tools'
            }
            default { throw "Unknown build-cache fixture $Kind." }
        }
        $discoverySources = @(& $gitProgram -C $root -c core.quotepath=off ls-files --cached --others --exclude-standard -- @sources |
            Where-Object { Test-Path -LiteralPath "$root/$_" -PathType Leaf })
        if ($LASTEXITCODE -or !$discoverySources) { throw 'Cannot enumerate build-cache fixture sources.' }
        $copy = New-DiscoveryCopy 'src'
        if ($Kind -ceq 'launcher') { New-Launcher $copy }
        elseif ($Kind -in 'index', 'guest') { Invoke-Git $copy init -q }
        & $Control $copy
    } finally {
        foreach ($key in $saved.Keys) {
            [Environment]::SetEnvironmentVariable($key, ($saved[$key] ?? [NullString]::Value), 'Process')
        }
    }
}

function New-CacheGuestReceipt([string] $Copy, [hashtable] $Inventory) {
    $package = $Inventory.Packages | Where-Object Id -ceq 'movement-rust'
    $inputPaths = @(Get-AddonInputs $package 'direct')
    $receipt = @{
        addon = $package.Id
        subject = $package.Path
        recordSha256 = Get-RecordHash $Inventory $package.Id
        inputPaths = $inputPaths
        inputs = Get-InputHashes $Copy $inputPaths
    } | ConvertTo-Json -Depth 5 | ConvertFrom-Json
    if ((Get-ReceiptState $Copy $Inventory $receipt) -cne 'current') { throw 'Expected a current guest receipt before editing.' }
    return $receipt
}
