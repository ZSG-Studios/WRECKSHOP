$texts = (@(Get-CrateTexts $packages) -join "`n").Replace("`r`n", "`n") + "`n"
$committedTexts = if (Test-Path -LiteralPath $textsPath) {
    [IO.File]::ReadAllText($textsPath).Replace("`r`n", "`n")
} else { '' }
Compare-NoticeText 'LICENSES/third-party/rust-crates.txt' $committedTexts $texts
