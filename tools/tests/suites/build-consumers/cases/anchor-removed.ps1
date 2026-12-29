param($copy, $list)
$list.Anchors = @($list.Anchors | Select-Object -Skip 1)
Assert-Findings (Get-Findings $copy $list) 'consumers: the anchor list differs from the one the check holds'
