param($copy, $list)
Edit-File "$copy/$register" (Get-RegisterLine $copy) ''
Assert-Findings (Get-Findings $copy $list) @(
    "consumers: register row is missing: $source"
    'consumers: register Scene has 47 rows, expected 48')
