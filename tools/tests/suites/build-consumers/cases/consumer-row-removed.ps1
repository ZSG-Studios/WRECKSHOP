param($copy, $list)
$list.Consumers = @($list.Consumers | Where-Object Id -cne 'C09')
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: missing required consumer C09'
    'consumers: unlisted consumer xmake.lua')
