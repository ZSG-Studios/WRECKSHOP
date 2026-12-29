. "$PSScriptRoot/../fixture.ps1" -Capacity
# Exercise both file orders and a populated child before and after a link.
foreach ($prefix in 'a','z') {
    $rel=".data/tmp/hard-$prefix/build"
    [void][IO.Directory]::CreateDirectory("$f/$rel/middle")
    Set-Content -LiteralPath "$f/$rel/middle/file" 'child'
    Set-Content -LiteralPath "$f/$rel/middle.bin" 'ordinary'
    $target="$f/.data/original-$prefix"
    Set-Content -LiteralPath $target 'linked'
    [void](New-Item -ItemType HardLink -Path "$f/$rel/$prefix.bin" -Target $target)
    if ((Get-EngineBuildLocation $f $rel).state -cne 'unresolved') { throw 'Hard link masked by other payload' }
}
'PASS inventory checks every file and sibling regardless of traversal order'
