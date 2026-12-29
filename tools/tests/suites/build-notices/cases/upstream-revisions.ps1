$current = [IO.File]::ReadAllText($noticesPath).Replace("`r`n", "`n")
$text = $current -replace '(?s)<!-- begin:(\w+) -->.*?<!-- end:\1 -->', ''
foreach ($source in & (Join-Path $toolsDirectory 'upstream.ps1')) {
    $row = [regex]::Match($text, '(?m)^\| `' + [regex]::Escape($source.Path) + '` \|.*$').Value
    $revisions = [regex]::Matches($row, '\b[0-9a-f]{40}\b').Value
    if ("$revisions" -cne $source.Pin) { "$($source.Path): notices say '$revisions', the pin is $($source.Pin)" }
}
