param($copy, $list)
$expected = foreach ($path in 'tools/addons/dotnet/pack.mjs', 'tools/addons/dotnet/validate.mjs') {
    $row = Get-Row $list.Adapters $path
    $row.State = 'done'
    $row.Replacement = 'README.md'
    $row.Remove('Result')
    "consumers: adapter decision, owner or state changed: $path"
    "consumers: $path names no result"
}
Assert-Findings (Get-Findings $copy $list) $expected
