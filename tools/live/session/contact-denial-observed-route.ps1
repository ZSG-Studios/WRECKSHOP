# Held original observation callbacks only. No admission, polling, new deadline or activation.
function Start-LiveContactDenialFromOriginalHost($Context,$HostPrefix,$AnchorTick) {
 $data=$Context.ContactDenialStartupData
 if($Context.mode -cne 'ContactDenial' -or !$data -or $data.Kind -cne 'SupervisedContactDenial' -or
    $Context.Contains('ContactDenialObservedRoute') -or @($Context.children).Count -ne 1 -or
    $Context.children[0].record.role -cne 'Host' -or $Context.children[0].record.attempt -ne 1 -or
    $Context.children[0].record.identity -ne $data.Selection.HostProcess){throw 'Original Host callback is absent, late or repeated.'}
 # TB82 re-reads the actual original lane row and frozen independent vector.
 # No claim, HostReady log or file presence substitutes for this occurrence.
 $binding=Set-LiveContactDenialObservedHostPlan $Context $HostPrefix $AnchorTick
 $input=$binding.Scenario.Plan.ClientA
 if($input.FileName -cne 'contact-denial-A.txt' -or $input.Bytes -isnot [byte[]] -or
    !$input.Bytes.Length -or $input.Bytes.Length -gt 16384 -or
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($input.Bytes)) -cne $input.Sha256){throw 'Original authored A input differs.'}
 # Existing original run-owned testing area, fixed original authored filename.
 $path=Join-Path $Context.paths.testing 'contact-denial-A.txt'
 if(Test-Path -LiteralPath $path){throw 'Original A input already exists.'}
 [IO.File]::WriteAllBytes($path,$input.Bytes)
 $Context.ContactDenialObservedRoute=@{Binding=$binding;Early=$null;Stage='AStarting';APath=$path;Failure=$null}
 try {
  Start-LiveSessionClient $Context A ([string]$data.Selection.PlayerA) 1 $path $input.Sha256
  $Context.ContactDenialObservedRoute.Stage='AStarted'
 } catch {$Context.ContactDenialObservedRoute.Failure='OriginalAStartFailed';throw}
 $binding
}
function Start-LiveContactDenialPassiveBFromOriginalA($Context,$Allocation,$HostPrefix,$ClientPrefix,$ScriptObservationRef) {
 $r=$Context.ContactDenialObservedRoute;$data=$Context.ContactDenialStartupData
 if($Context.mode -cne 'ContactDenial' -or !$r -or $r.Stage -cne 'AStarted' -or $r.Failure -or $r.Early -or
    @($Context.children).Count -ne 2){throw 'Original A callback is absent, late or repeated.'}
 $as=@($Context.children|Where-Object {$_.record.role -ceq 'A' -and $_.record.attempt -eq 1})
 if($as.Count -ne 1 -or $as[0].record.identity -ne $Allocation.Process){throw 'Original A allocation differs.'}
 # Actual parsed-load, Connected and native slot sources precede this handoff.
 # No movement checkpoint, baseline or later presenter claim gates passive B.
 $early=Set-LiveContactDenialObservedA $Context $r.Binding $Allocation $ScriptObservationRef $HostPrefix $ClientPrefix
 if($early.ClientB.Participant -cne 'B:1' -or $null -ne $early.ClientB.Script){throw 'Original B is not the authored passive recipient.'}
 $r.Early=$early;$r.Stage='BStarting'
 try {
  Start-LiveSessionClient $Context B ([string]$data.Selection.PlayerB) 1 $null $null
  $r.Stage='BStarted'
 } catch {$r.Failure='OriginalBStartFailed';throw}
 $early
}
function Complete-LiveContactDenialObservedRoute($Context,$ClosedPublic,$Lifetime,$ReviewedInterval,$ScopeObservation,$AReadback,$BReadback) {
 $r=$Context.ContactDenialObservedRoute
 if($Context.mode -cne 'ContactDenial' -or !$r -or $r.Stage -cne 'BStarted' -or $r.Failure){throw 'Original route has no complete source handoff.'}
 # This does not manufacture closed records or independent reviews.
 $result=Complete-LiveContactDenialPostClose $Context $r.Binding $r.Early $ClosedPublic $Lifetime $ReviewedInterval $ScopeObservation $AReadback $BReadback
 $r.Stage='Compared'
 $result
}
