param($copy)
New-Tool $copy
[IO.File]::WriteAllText("$copy/lib/hidden.dll", '')
[IO.File]::SetAttributes("$copy/lib/hidden.dll", 'Hidden, System')
Assert-Findings (Compare-ToolRecord $copy 'pins') "unexpected file $copy/lib/hidden.dll"
