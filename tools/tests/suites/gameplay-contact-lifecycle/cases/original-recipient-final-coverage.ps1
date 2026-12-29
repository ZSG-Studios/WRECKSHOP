param([hashtable] $Inputs = @{}, [string] $CaseRoot)

. "$PSScriptRoot/../../../../live/session/observations.ps1"
. "$PSScriptRoot/../../../../live/session/contact-original-collection.ps1"
$cursor=@{line=3; queued=[Collections.Generic.Queue[string]]::new()}
$record=@{role='B';attempt=1;identity=12L;log='client-b.log';baselineEpoch=2L}
$template='client_observation local_us=1 epoch={0} tick={1} body_id=17 position_mm=[-50, 0, 0] owner=Some(71) revision=12 contacts=2 baseline=false'
$cursor.queued.Enqueue(($template -f 2,1109))
if (Read-LiveContactFinalCoverage $cursor $record 1110) { throw 'Accepted a lagging original recipient.' }
foreach ($target in 1110,1111) {
    $cursor.queued.Enqueue(($template -f 2,$target))
    $phase=Read-LiveContactFinalCoverage $cursor $record 1110
    if ($phase.tick -ne $target -or $phase.epoch -ne 2 -or $phase.process -ne 12 -or
        $phase.line -ne $cursor.line) { throw 'Final contact coverage lost the original coordinates.' }
}
$cursor.queued.Enqueue(($template -f 3,1112))
$errorText=try { $null=Read-LiveContactFinalCoverage $cursor $record 1110; '' } catch { $_.Exception.Message }
if ($errorText -cne 'Original contact confirmation changed epoch or repeated baseline.') { throw 'Wrong epoch accepted.' }
'PASS contact original recipient lag, endpoint, crossing and epoch'
