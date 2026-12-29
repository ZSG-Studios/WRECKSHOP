#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

$inventory = Get-Inventory
$xmakeSource = Get-Content -LiteralPath "$root/xmake.lua" -Raw
# The native Linux menu can appear before ws. Check each declaration within its task.
$xmakeTasks = @(
    @{ Name = 'ws'; Default = '"list"'; Commands = $inventory.Commands.Xmake }
    @{ Name = 'linux'; Default = 'nil'; Commands = $inventory.Commands.XmakeLinux }
)
foreach ($task in $xmakeTasks) {
    $body = [regex]::Match($xmakeSource, '(?ms)^task\("' + $task.Name + '"\)\s*(.*?)(?=^task\(|\z)').Groups[1].Value
    $menus = [regex]::Matches($body, '\{nil, "command", "v", ' + $task.Default + ', "([^"]+)"\}')
    if ($menus.Count -ne 1 -or $menus[0].Groups[1].Value -cne ($task.Commands -join ', ')) {
        throw "Xmake $($task.Name) command inventory differs."
    }
}
Assert-Content 'tools/xmake.ps1' '&\s+\$xmake\s+ws\s+-P\s+\$root\b'
