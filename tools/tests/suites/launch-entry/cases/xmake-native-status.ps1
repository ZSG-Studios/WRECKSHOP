#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
# Probe and task must use the engine's native status even under a caller with a local LASTEXITCODE.
$source = Get-Content -LiteralPath "$PSScriptRoot/../../../../xmake.ps1" -Raw
if ($source -cnotmatch '\$probeExit = \$global:LASTEXITCODE\s+if \(\$probeExit -isnot \[int\] -or \$probeExit -ne 0' -or
    $source -cnotmatch '& \$xmake ws -P \$root @taskArgs\s+\$taskExit = \$global:LASTEXITCODE\s+if \(\$taskExit -isnot \[int\]\) \{ throw [^\r\n]+\s+if \(\$taskExit -ne 0\) \{ throw ') {
    throw 'The project probe or the Xmake task can lose a missing or failed native status.'
}
