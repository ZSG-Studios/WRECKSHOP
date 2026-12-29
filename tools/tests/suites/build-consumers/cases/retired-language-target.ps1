param($copy, $list)
foreach ($id in 'javascript', 'TypeScript') {
    $catalog = "$copy/tools/addons/catalog.psd1"
    $keep = Get-Content -LiteralPath $catalog -Raw
    Edit-File $catalog "@{ Id = 'luau'; " "@{ Id = '$id'; Profile = 'luau' }`n        @{ Id = 'luau'; "
    Assert-Findings (Test-Retired $copy @()) "consumers: retired language is back in tools/addons/catalog.psd1: $id"
    Set-Content -LiteralPath $catalog -Value $keep -NoNewline
    $expected = "$copy/tools/tests/expected.psd1"
    $keep = Get-Content -LiteralPath $expected -Raw
    Edit-File $expected "Languages = 'rust', " "Languages = 'rust', '$id', "
    Assert-Findings (Test-Retired $copy @()) "consumers: retired language is back in tools/tests/expected.psd1: $id"
    Set-Content -LiteralPath $expected -Value $keep -NoNewline
}
