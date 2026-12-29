param($copy)
[void][IO.Directory]::CreateDirectory($copy)
[IO.File]::WriteAllText("$copy/old.exe", '')
[void][IO.Directory]::CreateDirectory("$copy-elsewhere")
[IO.File]::WriteAllText("$copy-elsewhere/kept.txt", 'kept')
[void](New-Item -ItemType Junction -Path "$copy/linked" -Target "$copy-elsewhere")
[void][IO.Directory]::CreateDirectory("$copy.partial")
[IO.File]::WriteAllText("$copy.partial/half.exe", '')
Install-ToolFolder $copy 'pins' { param($folder) [IO.File]::WriteAllText("$folder/new.exe", 'new') } 6>$null
Assert-Findings (Get-ChildItem -LiteralPath $copy -Name -Force) '.record', 'new.exe'
Assert-Findings (Compare-ToolRecord $copy 'pins') @()
Assert-Findings ([IO.File]::ReadAllText("$copy-elsewhere/kept.txt")) 'kept'
if (!(Test-Path -LiteralPath "$copy.partial/half.exe")) { throw 'An unrelated partial installation was removed.' }
Install-ToolFolder $copy 'pins' { throw 'A recorded folder was installed again.' }
