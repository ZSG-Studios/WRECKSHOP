param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$lines = @(
    'client_observation local_us=1 epoch=21 tick=3024 body_id=9 position_mm=[-100, 0, 0] owner=None revision=0 contacts=0 baseline=true'
    'client_view phase=movement local_us=2 epoch=21 tick=3024 body_id=9'
    'client_observation local_us=3 epoch=21 tick=3026 body_id=9 position_mm=[-100, 0, 0] owner=None revision=0 contacts=0 baseline=false'
    'client_input local_us=4 epoch=21 sequence=1 confirmed_tick=3026 target_tick=3030 action=take'
)
$lines | Set-Content -LiteralPath (Join-Path $scratch 'batched.log')
$client = Read-LiveRejoinReviewRecipient $scratch 'batched.log' 81
if ($client.inputs.Count -ne 1 -or $client.inputs[0].confirmedTick -ne 3026) { throw 'Lost batched confirmation' }
$lines[3] = $lines[3].Replace('confirmed_tick=3026','confirmed_tick=3024')
$lines | Set-Content -LiteralPath (Join-Path $scratch 'stale.log')
Assert-Refused 'Rejoin input does not cite the latest preceding confirmation' {
    Read-LiveRejoinReviewRecipient $scratch 'stale.log' 81
}
[pscustomobject]@{Id='latest-confirmation-at-dispatch'}
