param($copy)
$installed = New-Toolchain $copy
Write-ToolRecord $installed 'other'
$answer = Get-CargoAnswers $copy 'build'
if ("$answer" -cnotlike "$refused*was installed from other pins") { throw "$answer" }
