param($copy)
New-Tool $copy
$bytes = [IO.File]::ReadAllBytes("$copy/lib/libc/advapi32.def"); $bytes[0]++
[IO.File]::WriteAllBytes("$copy/lib/libc/advapi32.def", $bytes)
Assert-Findings (Compare-ToolRecord $copy 'pins') "changed file $copy/lib/libc/advapi32.def"
