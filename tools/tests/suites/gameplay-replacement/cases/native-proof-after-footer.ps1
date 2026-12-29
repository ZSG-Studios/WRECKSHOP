param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$f = New-ReplacementFixture -InMemory
$view = @{Epoch=21;BaselineTick=81}
$seen = Read-LiveReplacementAuthority $f.Host $f.Sources $f.Step $view
$f.Sources.Terminal = @{Journal=$null}
if (Read-LiveReplacementAuthority $f.Host $f.Sources $f.Step $view) { throw 'Open journal earned terminal credit' }
$f.Host += @(
    '{"kind":"hostStop","sequence":4,"tick":90,"appExitCode":0}'
    '{"kind":"end","complete":true,"stopComplete":true,"written":4,"attempted":4,"droppedRecords":0,"incompleteTicks":0,"workerTelemetryDrops":0,"lastTick":90}'
)
$binding = @{Run=77;Session=77;Host=101;OldProcess=102;NewProcess=103;OldPeer=501;NewPeer=502
    OldEpoch=19;NewEpoch=21;Player=40;ClockInstance=4;ClockEpoch=5}
$null = Read-LiveReplacementAuthority $f.Host $f.Sources $f.Step $view
$journal = $f.Sources.Terminal.Journal
if ((Read-LiveNativeBeforeExpiry $binding $journal $seen.Claim).Status -cne 'before') { throw 'Closed proof missing' }
$journal.Rows[2].nativePoint.bits = '4023000000000000'
$message = $null
try { $null = Read-LiveNativeBeforeExpiry $binding $journal $seen.Claim } catch { $message = $_.Exception.Message }
if ($message -notlike '*substitutes exact bits*') { throw 'Mutated terminal point credited' }
'native-proof-after-footer'
