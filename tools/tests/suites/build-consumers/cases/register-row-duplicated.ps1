param($copy, $list)
$line = Get-RegisterLine $copy
Edit-File "$copy/$register" $line "$line`n$line"
Assert-Findings (Get-Findings $copy $list) "consumers: register repeats $source"
