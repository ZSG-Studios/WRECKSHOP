param($copy, $list)
$planted = 'addons/javascript/movement/addon.toml', 'addons/typescript/movement/shared/src/addon.ts',
    'sdk/runtimes/quickjs/adapter.c'
foreach ($file in $planted) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$copy/$file"))
    Set-Content -LiteralPath "$copy/$file" -Value ''
}
Assert-Findings (Test-Retired $copy $planted) @($planted.ForEach({ "consumers: retired consumer is back: $_" }))
# The whole check reports them too.
$found = Get-Findings $copy $list
foreach ($file in $planted) {
    if ("consumers: retired consumer is back: $file" -cnotin $found) { throw "not reported: $file" }
}
