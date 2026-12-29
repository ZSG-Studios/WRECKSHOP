param($copy, $list)
$line = Get-RegisterLine $copy
Edit-File "$copy/$register" $line $line.Replace('#graphics', '#native-and-guest-foundation')
Assert-Findings (Get-Findings $copy $list) "consumers: register checks changed for $source"
