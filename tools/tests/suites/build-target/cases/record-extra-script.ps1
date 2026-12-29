param($copy)
New-Tool $copy
[IO.File]::WriteAllText("$copy/git.bat", '')
Assert-Findings (Compare-ToolRecord $copy 'pins') "unexpected file $copy/git.bat"
