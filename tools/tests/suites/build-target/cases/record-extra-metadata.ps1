param($copy)
New-Tool $copy
[IO.File]::WriteAllText("$copy/lib/libcore.rmeta", '')
Assert-Findings (Compare-ToolRecord $copy 'pins') "unexpected file $copy/lib/libcore.rmeta"
