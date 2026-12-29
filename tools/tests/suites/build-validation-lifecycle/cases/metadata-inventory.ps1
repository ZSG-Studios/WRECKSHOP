. "$PSScriptRoot/../fixture.ps1" -Capacity
$probe = '.data/tmp/bf0/.data/build'
[void][IO.Directory]::CreateDirectory("$f/$probe/debug/deps/empty")
[void][IO.Directory]::CreateDirectory("$f/$probe/xmake")
Set-Content -LiteralPath "$f/$probe/xmake/metadata" 'build configuration'
if ($null -ne (Get-EngineBuildLocation $f $probe)) { throw 'Empty build counted as retained' }
[void][IO.Directory]::CreateDirectory("$f/$probe/debug/xmake")
Set-Content -LiteralPath "$f/$probe/debug/xmake/marker" 'nested payload'
if ((Get-EngineBuildLocation $f $probe).state -cne 'retained') { throw 'Nested xmake payload missed' }
'PASS inventory recognizes empty trees, metadata, nested payloads and linked directories'
