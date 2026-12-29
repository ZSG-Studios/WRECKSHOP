param($copy, $list)
$list.Products = @($list.Products | Where-Object { $_ -cne 'luau luau addon.luac' })
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: unlisted product luau luau addon.luac'
    'consumers: 8 products, expected 9')
