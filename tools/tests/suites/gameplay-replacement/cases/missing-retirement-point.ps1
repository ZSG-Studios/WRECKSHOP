param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f = New-ReplacementFixture -InMemory
$view = @{Epoch=21;BaselineTick=81}
$i = 2
$lines = $f.Host.Clone()
$lines[$i] = $lines[$i].Replace('nativePoint','omitted')
if (Read-LiveReplacementAuthority $lines $f.Sources $f.Step $view) { throw 'Absent native point credited' }
'missing-retirement-point'
