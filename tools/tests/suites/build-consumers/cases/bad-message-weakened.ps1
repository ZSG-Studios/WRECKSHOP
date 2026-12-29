param($copy, $list)
$list.BadModules[0].Message = ''
$list.BadModules[1].Message = 'module'
Assert-Findings (Get-Findings $copy $list) @(
    "consumers: bad module message changed: $($list.BadModules[0].Id)"
    "consumers: bad module message changed: $($list.BadModules[1].Id)")
