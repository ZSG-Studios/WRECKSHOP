. "$PSScriptRoot/../fixture.ps1"
$reviewPath = Join-Path $l 'review.scope.json'
Write-SlotRecord $reviewPath @{slot='review';job='review-job';phase='empty';mode='apply';requirePlanApproval=$true;roots=@('build/owned');retain=@()}
$reviewSha = (Get-FileHash -LiteralPath $reviewPath).Hash
End-Launcher (Start-Launcher @('--init-slot=review','--phase=empty') '' 'review-job' $reviewSha) fail 'requires the native validation lifecycle'
if (Test-Path -LiteralPath (Join-Path $l 'review.ticket.json')) { throw 'Legacy launcher admitted reviewed cleanup' }
$u=Scope 'foreign' 'foreign-job' 'empty' 'apply' @('logs')
End-Launcher (Start-Launcher @('--init-slot=foreign','--phase=empty') '' 'foreign-job' $u) fail 'Unowned cleanup scope'
$v=Scope 'preview' 'preview-job' 'empty' 'preview'
End-Launcher (Start-Launcher @('--init-slot=preview','--phase=empty') '' 'preview-job' $v) pass
End-Launcher (Start-Launcher @('--last-consumer','pass') 'preview' 'preview-job' $v) pass 'held in preview'
if(!(Test-Path -LiteralPath "$f/.data/tmp/validation-preview/build/owned/generated.bin") -or (Test-Path -LiteralPath "$l/preview.finished.json")){throw 'Preview cleaned data'}
'PASS unowned rejected and preview preserves bytes'
