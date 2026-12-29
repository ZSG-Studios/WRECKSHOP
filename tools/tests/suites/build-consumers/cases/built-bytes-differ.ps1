param($copy, $list)
[IO.File]::WriteAllBytes("$copy/new.bin", [byte[]](1, 2, 3))
$hash = '039058C6F2C0CB492C533B0A4D14EF77CC0F78ABCCCED5287D84A1A2011CFB81'
Assert-Findings (Compare-Artifact "$copy/new.bin" $hash) @()
Assert-Findings (Compare-Artifact "$copy/new.bin" '') 'consumers: no frozen reference hash for new.bin'
[IO.File]::WriteAllBytes("$copy/new.bin", [byte[]](1, 2, 4))
Assert-Findings (Compare-Artifact "$copy/new.bin" $hash) 'consumers: new.bin differs from its reference'
