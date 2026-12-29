#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

$legacyPath = '\b(?:game[\\/](?:host|src|worker|wasm|addons|experiences)|wasm[\\/]addons|libraries[\\/]wasmtime)(?![\w-])'
$upstreamScript = Join-Path $toolsDirectory 'upstream.ps1'
$toolSources = Get-ChildItem -LiteralPath $toolsDirectory -Recurse -File -Include '*.ps1','*.psd1','*.proj','*.mjs','*.rs' |
    Where-Object { $_.FullName -ne $PSCommandPath }
$stalePaths = $toolSources | Select-String -Pattern $legacyPath | Where-Object {
    # Wasmtime's original subtree trailer is still needed to identify its pinned revision.
    $_.Path -ne $upstreamScript -or
    $_.Line.Trim() -cne '$record = Invoke-SourceGit log -1 ''--grep=^git-subtree-dir: libraries/wasmtime/*$'' ''--format=%b'' HEAD'
}
if ($stalePaths) { throw "Stale tooling paths:`n$($stalePaths -join "`n")" }
