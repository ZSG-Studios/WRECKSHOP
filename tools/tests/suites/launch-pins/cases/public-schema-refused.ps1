param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

$pinCommand = Get-Command $pinScript
if ($pinCommand.Parameters.ContainsKey('Schema')) {
    throw 'The public pin script must not accept diagnostic schema selection.'
}
