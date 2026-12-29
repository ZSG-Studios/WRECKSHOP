param($copy, $list)
$module = [byte[]](@(0, 97, 115, 109, 1, 0, 0, 0, 7, 10, 1, 6) + [Text.Encoding]::ASCII.GetBytes('memory') + @(2, 0))
foreach ($bad in $list.BadModules | Where-Object Id -cin 'wrong-magic', 'truncated', 'memory-renamed') {
    $damaged = New-BadModule $module $bad
    if ([Convert]::ToHexString($damaged) -ceq [Convert]::ToHexString($module)) { throw "$($bad.Id) changed nothing" }
}
$list.BadModules = @($list.BadModules | Where-Object Id -cne 'truncated')
Assert-Findings (Get-Findings $copy $list) 'consumers: missing bad module truncated'
