#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

$inventory = Get-Inventory
$sessionModeGuard = ($inventory.LiveSessionModes | ForEach-Object { 'mode ~= "' + $_ + '"' }) -join ' and '
Assert-Content 'xmake.lua' ('(?m)^\s*if mode and ' + [regex]::Escape($sessionModeGuard) + ' then\s*$')
$sessionModeSet = ($inventory.LiveSessionModes | ForEach-Object { "'$_'" }) -join ','
Assert-Content 'tools/live/session.ps1' ('(?m)^\s*\[ValidateSet\(' + [regex]::Escape($sessionModeSet) +
    '\)\]\[string\] \$Mode = ''Full'',\s*$')
Assert-Content 'tools/tests/multiplayer/frames.ps1' '\[ValidateSet\(''Blank'', ''A'', ''B'', ''BClean'', ''BCrash'', IgnoreCase = \$false\)\]'
