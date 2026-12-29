#Requires -Version 7.2
$tupleReader=Join-Path $PSScriptRoot 'paired-verdict/tuple.ps1'
if ((Get-FileHash -LiteralPath $tupleReader -ErrorAction Stop).Hash -cne 'BE66E42C2642E68B19C698C8C62A68160AB6EFD4263B7A73EDA9130174C45E9D') { throw 'Gameplay tuple reader changed' }
. $tupleReader

$trialFinishReader = Join-Path $PSScriptRoot '../session/trial-public-finish.ps1'
Assert-EV47CodePin $trialFinishReader 'A9F69FB843A28B19CF43A11688B5EC108212CA9A17C50B6CA214778751FF9B00'
. $trialFinishReader
$launcherDescriptorReader = Join-Path $PSScriptRoot 'paired-verdict/launcher-descriptor.ps1'
Assert-EV47CodePin $launcherDescriptorReader '6EF344BBA9D27D71875B4F99E73F7D5C9D5FAB565220395EE7769F99A2A51000'
. $launcherDescriptorReader
