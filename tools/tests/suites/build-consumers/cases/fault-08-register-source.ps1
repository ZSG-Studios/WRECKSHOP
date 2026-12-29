param($copy, $list)
Edit-File "$copy/$register" $source 'invented/path.tscn'
Assert-Findings (Get-Findings $copy $list) @(
    "consumers: register row is missing: $source"
    'consumers: register row is not frozen: invented/path.tscn')
