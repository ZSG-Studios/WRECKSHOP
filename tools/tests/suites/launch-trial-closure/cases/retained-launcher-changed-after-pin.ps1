param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../descriptors.ps1"
$zero=New-Case zero
[IO.File]::AppendAllText($zero.LauncherFile.Path,' ')
Refusal 'retained launcher changed after pin' 'Independent selected launcher file pin differs' {Read-Case $zero}
