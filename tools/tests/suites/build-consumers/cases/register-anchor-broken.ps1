param($copy, $list)
$line = Get-RegisterLine $copy
Edit-File "$copy/$register" $line $line.Replace('#graphics', '#graphic')
Assert-Findings (Get-Findings $copy $list) @(
    "consumers: register links to a missing heading for $source"
    "consumers: register checks changed for $source")
