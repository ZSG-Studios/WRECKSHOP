# Selected original caller only. All operations use the existing supervised lifecycle.
function Invoke-LiveContactOriginalCollection($Context) {
 $observedTick=Wait-LiveAnchorSource $Context
 $originalHost=$Context.ContactDenialRetainedHostAnchor
 if(!$originalHost -or $originalHost.LaneCommit.Tick -ne $observedTick){throw 'Original retained Host lane source unavailable.'}
 $vectorPath="$PSScriptRoot/../../tests/multiplayer/contact-denial/expected.psd1"
 if((Get-FileHash -LiteralPath $vectorPath).Hash -cne $Context.ContactDenialStartupData.Selection.VectorSha256){throw 'Original independent vector changed.'}
 $vector=Import-PowerShellDataFile -LiteralPath $vectorPath
 if($observedTick -gt [long]::MaxValue-$vector.MinimumAnchorLeadTicks){throw 'Original anchor overflow.'}
 $anchor=[long]($observedTick+$vector.MinimumAnchorLeadTicks)
 $binding=Start-LiveContactDenialFromOriginalHost $Context $originalHost $anchor
 Wait-LiveSignal $Context 'contact-original-a-registration' @{Kind='ContactDenialOriginalA';SourceRole='A'}
 $r=$Context.ContactDenialObservedRoute
 if($r.Stage -cne 'BStarted'){throw 'Original passive B handoff unavailable.'}
 # Required baselines remain AFTER passive B starts. They are never B admission inputs.
 foreach($role in 'A','B'){
  Wait-LiveSignal $Context "contact-$role-first-baseline" @{Kind='FirstBaseline';SourceRole=$role;ByTick=$binding.Scenario.Plan.FirstOfferTick}
 }
 Wait-LiveSignal $Context 'contact-original-final' @{Kind='ConfirmedTick';SourceRole='Host';Tick=$binding.Scenario.Plan.FinalAuthorityTick}
 foreach($role in 'B','A','Host'){Stop-LiveRole $Context $role Clean}
 # Existing finally owns terminal/drain/cleanup. No independent review is resolved here.
 $plan=@{Mode='ContactDenial';AnchorTick=$anchor;Original=$binding.Scenario.Plan;Steps=@(
    @{Action='Start';Role='A';Attempt=1;Script=$r.APath;ScriptSha256=$binding.Scenario.Plan.ClientA.Sha256},
    @{Action='Start';Role='B';Attempt=1;Script=$null;ScriptSha256=$null})}
 @{Plan=$plan;AnchorSourceTick=$observedTick;AnchorLeadTicks=$vector.MinimumAnchorLeadTicks;
   AnchorTick=$anchor;CollectionState='PendingIndependentClosureReview'}
}
