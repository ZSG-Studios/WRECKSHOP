$tools = [IO.Path]::GetFullPath("$PSScriptRoot/../../..")
$root = Split-Path -Parent $tools
$scratch = $CaseRoot
. "$tools/live/trace.ps1"
. "$tools/live/session/observations.ps1"
. "$tools/live/session/trial-public-finish.ps1"
. "$tools/live/session/trial-launcher-closure.ps1"

function Assert-ClosureRefusal([string] $Name, [string] $Message, [scriptblock] $Action) {
    try { & $Action | Out-Null }
    catch { if ($_.Exception.Message -clike $Message) { "PASS $Name"; return }; throw }
    throw "Unexpected trial closure success: $Name"
}
