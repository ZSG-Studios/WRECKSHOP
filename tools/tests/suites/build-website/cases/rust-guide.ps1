$guide = 'guides/check-an-addon/index.html'
if ($Pages -cnotcontains $guide -or
    !(Select-String -Quiet -SimpleMatch -Pattern 'movement-rust' -LiteralPath (Join-Path $Dist $guide))) {
    throw 'Missing website Rust guide or movement-rust content.'
}
