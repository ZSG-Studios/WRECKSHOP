#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $ScenarioFile,
    [Parameter(Mandatory)][string] $ConnectionHooks,
    [string] $PinsFile,
    [ValidateSet('Full','EarlyMovement','RejoinVariant','Protocol','OfflineLocal','LaneLimit','GameplayZero','GameplayImpaired','ContactDenial','H11')][string] $Mode = 'Full',
    [ValidatePattern('\A[0-9A-Fa-f]{64}\z')][string] $IncompatibleSha256,
    [ValidateSet('crash-rejoin-inside-timeout','concurrent-same-player')][string] $Variant,
    [string] $VariantRegistryFile,
    [ValidatePattern('\A[0-9A-F]{64}\z')][string] $VariantRegistrySha256,
    [string] $Bind = '127.0.0.1:24061',
    [ValidateLength(1,40)][ValidatePattern('(?-i:\A[a-z0-9]+(?:-[a-z0-9]+)*\z)')][string] $RunLabel = 'two-clients',
    [ValidateRange(10,3600)][int] $TimeoutSeconds = 300,
    [Collections.IDictionary] $ContactDenialFixtureSelection = $null,
    [ValidatePattern('(?-i:\A[0-9A-F]{64}\z)')][string] $ContactDenialFixtureSha256,
    [Collections.IDictionary] $OrdinaryFullFixtureSelection = $null,
    [ValidatePattern("(?-i:\A[0-9A-F]{64}\z)")][string] $OrdinaryFullFixtureSha256
)
$ErrorActionPreference = 'Stop'

function Resolve-LiveD29StartupReview($Mode,$Pins,$ExplicitFullSetup) {
 if($Mode -cne 'Full'){return $null}
 $r=$Pins.D29StartupSelection
 if($null -eq $r){
  if($ExplicitFullSetup){throw 'Explicit native Full startup requires an independently reviewed D29 case.'}
  return $null
 }
 $keys=@('SchemaVersion','Case','ScenarioSha256','MapSha256','SourceSha256','HookSha256','ReviewRef')
 if($r -isnot [Collections.IDictionary] -or $r.Count -ne 7 -or @($keys|Where-Object {$_ -cnotin $r.Keys}).Count -or
   ($r.SchemaVersion -isnot [int] -and $r.SchemaVersion -isnot [long]) -or $r.SchemaVersion -ne 1 -or
   $r.Case -isnot [string] -or $r.Case -cnotin @('FullDisplay','AddonDenial') -or
   $r.ReviewRef -isnot [string] -or [string]::IsNullOrWhiteSpace($r.ReviewRef)){throw 'Original reviewed D29 startup selection unavailable.'}
 $hook=$Pins.HookSha256 ?? $Pins.ConnectionHooksSha256
 if($Pins.HookSha256 -and $Pins.ConnectionHooksSha256 -and $Pins.HookSha256 -cne $Pins.ConnectionHooksSha256){throw 'Original reviewed hook pins conflict.'}
 foreach($pair in @(@('ScenarioSha256',$Pins.ScenarioSha256),@('SourceSha256',$Pins.SourceSha256),@('HookSha256',$hook),@('MapSha256','49C0AF6B165AACD0A3B114179E892C09DA1BFF6C4115098447DDF4E957395838'))){
  if($r[$pair[0]] -isnot [string] -or $r[$pair[0]] -cnotmatch '\A[0-9A-F]{64}\z' -or $r[$pair[0]] -ceq ('0'*64) -or
     $r[$pair[0]] -cne $pair[1]){throw 'Original reviewed D29 source binding differs.'}
 }
 if($r.ScenarioSha256 -cne '71925F8791A25B3FFA221246EC30FD965DDEBFB7650C060CAA31BABE9C72CCC7'){throw 'D29 requires its original independently reviewed scenario.'}
 if(($r.Case -ceq 'FullDisplay' -and !$ExplicitFullSetup) -or ($r.Case -ceq 'AddonDenial' -and $ExplicitFullSetup)){throw 'Original D29 case and typed native startup contradict.'}
 # Correspondence only. The independently reviewed original pins/setup remain external prerequisites.
 ([ordered]@{Case=$r.Case;ScenarioSha256=$r.ScenarioSha256;MapSha256=$r.MapSha256;SourceSha256=$r.SourceSha256;
  HookSha256=$r.HookSha256;ReviewRef=$r.ReviewRef;ClaimsOnly=$true}).AsReadOnly()
}
function Bind-LiveD29StartupReview($Context,$Review) {
 if($Context.Contains('D29StartupBinding') -or $Context.hookContext.ContainsKey('D29ControlExercise')){throw 'Original D29 startup binding already supplied.'}
 if(!$Review){
  if($Context.FullDisplayStartupData){throw 'Native Full startup cannot use an unclassified control case.'}
  return $null
 }
 if($Context.mode -cne 'Full' -or $Context.identity -isnot [long] -or $Context.identity -le 0 -or @($Context.children).Count -ne 0 -or $Review.Case -cnotin @('FullDisplay','AddonDenial')){throw 'Original D29 startup binding is late or unrelated.'}
 $nativeCase='AddonDenial';$plannedHost=$null
 if($Review.Case -ceq 'FullDisplay'){
  $nativeCase='D29Display';$d=$Context.FullDisplayStartupData;$s=$d.Selection
  if($d.Kind -cne 'SupervisedOrdinaryFull' -or $s -isnot [Collections.IDictionary] -or $s.Count -ne 5 -or
     $s.Mode -isnot [string] -or $s.Mode -cne 'Full' -or $s.ScenarioSha256 -cne $Review.ScenarioSha256 -or
     $s.Run -isnot [long] -or $s.Session -isnot [long] -or $s.HostProcess -isnot [long] -or
     $s.Run -ne $Context.identity -or $s.Session -ne $Context.identity -or $s.HostProcess -le 0){throw 'Original typed Full scope differs from reviewed case.'}
  if($d.NativeField -isnot [string] -or [Text.Encoding]::UTF8.GetByteCount($d.NativeField) -gt 2048){throw 'Original bounded native startup field unavailable.'}
  $wire=$d.NativeField|ConvertFrom-Json -AsHashtable -ErrorAction Stop
  foreach($field in 'run','session','host'){
   if(($wire[$field] -isnot [int] -and $wire[$field] -isnot [long]) -or $wire[$field] -le 0){throw 'Original native startup coordinate type differs.'}
  }
  if($wire.run_label -isnot [string] -or $wire.scenario_sha256 -isnot [string]){throw 'Original native startup text type differs.'}
  if($wire.Count -ne 7 -or ($wire.schema -isnot [int] -and $wire.schema -isnot [long]) -or $wire.schema -ne 1 -or $wire.kind -isnot [string] -or $wire.kind -cne 'SupervisedOrdinaryFull' -or $wire.run_label -cne $Context.runId -or
     $wire.run -ne $s.Run -or $wire.session -ne $s.Session -or $wire.host -ne $s.HostProcess -or $wire.scenario_sha256 -cne $s.ScenarioSha256){throw 'Original native and launcher startup fields differ.'}
  if($Context.processSeed -isnot [long] -or $Context.processSeed -lt 0 -or [decimal]$s.HostProcess -ne ([decimal]$Context.processSeed+1)){throw 'Original planned Host allocation differs.'}
  $plannedHost=$s.HostProcess
 } elseif($Context.FullDisplayStartupData){throw 'Addon denial cannot carry per-player display startup.'}
 $Context.hookContext.mode='Full';$Context.hookContext.D29ControlExercise=$Review.Case
 # The source-selected typed native caller is paired here; actual receipt/closure is still unobserved.
 $bound=([ordered]@{Case=$Review.Case;NativeCaseExpected=$nativeCase;ScenarioSha256=$Review.ScenarioSha256;
    Run=$Context.identity;Session=$Context.identity;HostProcess=$plannedHost;ClaimsOnly=$true;ReviewRef=$Review.ReviewRef}).AsReadOnly()
 $Context.D29StartupBinding=$bound
 $bound
}

$reviewedD29Case=$null
$d29StartupReview=$null

function Get-LiveControlFailureCategory($HookContext) {
 $category=$HookContext.controlFailureCategory
 if($category -is [string] -and $category -cin @(
  'control-precondition-failed','control-publication-failed','control-reply-unobserved',
  'control-reply-read-failed','control-reply-decode-failed','control-reply-retention-failed',
  'control-proof-validation-failed','control-proof-publication-failed',
  'control-original-cutoff-failed','control-native-unavailable')){return $category}
 return $null
}


function Get-LiveTrialSessionSelection([string] $Mode, [string] $RunLabel, $Pins) {
    if ($Mode -cnotin 'GameplayZero', 'GameplayImpaired') { throw 'Use an exact gameplay trial mode.' }
    $label = if ($Mode -ceq 'GameplayZero') { 'gameplay-zero' } else { 'gameplay-impaired' }
    if ($RunLabel -and $RunLabel -cne $label) { throw 'Gameplay trial run label does not match its mode.' }
    $profile = $Pins.TrialProfile
    if ($profile -isnot [Collections.IDictionary] -or $profile.Mode -cne $Mode -or
        $profile.Feature -cne 'gameplay-trial' -or
        ($profile.ProjectSchema -isnot [int] -and $profile.ProjectSchema -isnot [long]) -or $profile.ProjectSchema -ne 3 -or
        ($profile.FinalOffset -isnot [int] -and $profile.FinalOffset -isnot [long]) -or $profile.FinalOffset -ne 57 -or
        $profile.SupplementalGameplayProfileSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $Pins.ArtifactSha256.module -cnotmatch '\A[0-9A-F]{64}\z') {
        throw 'The current mode requires its reviewed schema 3 gameplay trial profile and guest pin.'
    }
    [ordered]@{ Mode = $Mode; Label = $label; Profile = $profile }
}

function Get-LiveSessionStageArguments([string] $RunDirectory, [string] $GuestSha256, $TrialSelection) {
    $arguments = @{ RunDirectory = $RunDirectory; GuestSha256 = $GuestSha256 }
    if ($TrialSelection) { $arguments.Add('TrialMode', $TrialSelection.Mode) }
    $arguments
}

# Called only by the managed selected-session continuation after stage and native observation checks.
function Publish-LiveSessionTrialSelection {
    param(
        [string] $RepositoryRoot, [Collections.IDictionary] $Context, [Collections.IDictionary] $Pins,
        [Collections.IDictionary] $VerifiedStage, [Collections.IDictionary] $RetainedFact,
        [byte[]] $RetainedRowBytes, [string] $RetainedRowSha256, [string] $ReviewedIncompatibleSha256
    )
    if ($Context.mode -cnotin 'GameplayZero','GameplayImpaired' -or $Context.trialHandoff) {
        throw 'A selected session admits its original native row exactly once.'
    }
    $handoffArgs = @{
        RepositoryRoot=$RepositoryRoot; Context=$Context; Pins=$Pins; VerifiedStage=$VerifiedStage
        ReviewedAnchor=$RetainedFact; VerifiedRetainedFact=$RetainedFact
        VerifiedRowSha256=$RetainedRowSha256; VerifiedRetainedRowBytes=$RetainedRowBytes
        ReviewedIncompatibleSha256=$ReviewedIncompatibleSha256
    }
    $handoff = New-LiveTrialLauncherHandoff @handoffArgs
    $Context.trialHandoff = $handoff
    $admission = $handoff.Admission
    $Context.trialHandoffEvidence = [ordered]@{
        status='selection-admitted'; mode=$Context.mode; run=$Context.runId
        stageManifestSha256=$VerifiedStage.ManifestSha256; selectionSha256=$admission.SelectionSha256
        retainedFact=$admission.VerifiedFact; retainedRowSha256=$admission.RowSha256
        gameplayClosure='pending independent observed Host and both recipients through final tick'
    }
}

function Complete-LiveSessionTrialSelection {
    param([string] $RepositoryRoot, [Collections.IDictionary] $Context, [Collections.IDictionary] $OwnerVerifiedReceipt)

    if ($Context.mode -cnotin 'GameplayZero','GameplayImpaired' -or !$Context.trialHandoff -or
        $Context.trialHandoffEvidence.status -cne 'selection-admitted') {
        throw 'No matching pending selected-session admission.'
    }
    $clients = Read-LiveTrialLauncherBound -RepositoryRoot $RepositoryRoot -Context $Context -Handoff $Context.trialHandoff -OwnerVerifiedReceipt $OwnerVerifiedReceipt
    $Context.trialHandoffEvidence.acceptanceSha256 = $clients.ResultSha256
    $Context.trialHandoffEvidence.bound = $clients.Bound
    $Context.trialHandoffEvidence.status = 'host-bound'
    $clients
}

# The managed owner supplies genuine data at these fixed observation seams.
function Invoke-LiveSessionTrialAfterHost {
    param(
        [string] $RepositoryRoot, [Collections.IDictionary] $Context, [Collections.IDictionary] $Pins,
        [Collections.IDictionary] $VerifiedStage
    )
    $mismatchPin = $Pins.TrialMismatchSha256
    if ($mismatchPin -isnot [string] -or $mismatchPin -cnotmatch '\A[0-9A-F]{64}\z' -or
        $mismatchPin -cin @($Pins.ArtifactSha256.Values)) { throw 'Selected trial lacks a separate reviewed incompatible image pin.' }
    $native = Get-LiveManagedTrialNativeObservation -Context $Context -VerifiedStage $VerifiedStage -ReviewedIncompatibleSha256 $mismatchPin
    if (!$native -or !$native.Fact -or !$native.RowBytes -or !$native.RowSha256 -or $native.IncompatibleSha256 -cne $mismatchPin) {
        throw 'Selected trial lacks the independently verified original native row or mismatch image pin.'
    }
    $selectionArgs = @{
        RepositoryRoot=$RepositoryRoot; Context=$Context; Pins=$Pins; VerifiedStage=$VerifiedStage
        RetainedFact=$native.Fact; RetainedRowBytes=$native.RowBytes; RetainedRowSha256=$native.RowSha256
        ReviewedIncompatibleSha256=$native.IncompatibleSha256
    }
    Publish-LiveSessionTrialSelection @selectionArgs
    $observed = Get-LiveManagedTrialHostReceipt -Context $Context -Admission $Context.trialHandoff.Admission
    $clients = Complete-LiveSessionTrialSelection $RepositoryRoot $Context $observed
    $adapter = $Context.trialHandoff.Plan.TrialPlan.AuthorAdapter
    $trial = $Context.trialHandoff.Plan.Proposal
    $current = Get-LiveHostTick $Context
    if ($null -eq $current -or $current -ge $trial.AnchorTick) { throw 'Selected trial anchor expired before A.' }
    $workspace = Get-LiveTrialLauncherWorkspace $RepositoryRoot $Context
    if ($adapter.Script.FileName -cnotmatch '\Asupplemental-gameplay-(zero|impaired)-A\.txt\z') {
        throw 'Selected trial lacks its exact authored script leaf.'
    }
    $scriptPath = Join-Path $workspace $adapter.Script.FileName
    $scriptBytes = [byte[]]$clients.ClientA.RolePlan.Input.Bytes.Clone()
    $scriptDigest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($scriptBytes))
    if ($scriptDigest -cne [Convert]::ToHexString([byte[]]$Context.trialHandoff.Admission.AuthoredSelection.scope.script_a_sha256)) {
        throw 'Selected trial A script differs from the admitted exact bytes.'
    }
    if((Get-FileHash -LiteralPath $scriptPath).Hash -cne $scriptDigest){throw 'Original trial script changed after Host acceptance.'}
    $plan = [ordered]@{
        Mode=$Context.mode; AnchorTick=$trial.AnchorTick; SegmentTick=$trial.SegmentTick; FinalTick=$trial.FinalTick
        BeforeB=$adapter.BeforeB; Signals=$adapter.Signals; Steps=@($adapter.PostAnchorSteps)+@($adapter.FinishSteps)
        ScriptSha256=$scriptDigest; SelectionSha256=$Context.trialHandoff.Admission.SelectionSha256
        AcceptanceSha256=$clients.ResultSha256
    }
    $plan.Steps[0] = $plan.Steps[0].Clone()
    $plan.Steps[0].Script = $scriptPath
    $planHash = Write-LiveMaterializedPlan $plan $Context.paths.validation
    $Context.trialClientStart = $clients
    try {
        Start-LiveSessionClient $Context A A 1 $scriptPath $scriptDigest -GameplayFixture
        Wait-LiveSignal $Context 'supplemental-a-baseline' $adapter.Signals['supplemental-a-baseline']
        # As for ordinary A, count only the unelapsed lead before the anchored observation.
        $waitSeconds = Get-LivePreStartWaitSeconds (Get-LiveHostTick $Context) $trial.AnchorTick
        Wait-LiveSignal $Context $adapter.BeforeB $adapter.Signals[$adapter.BeforeB] -Seconds $waitSeconds
        Start-LiveSessionClient $Context B B 1 $null $null -GameplayFixture
        Wait-LiveSignal $Context 'supplemental-b-baseline' $adapter.Signals['supplemental-b-baseline']
    } finally { $Context.Remove('trialClientStart') }
    Wait-LiveSignal $Context 'supplemental-drain' $adapter.Signals['supplemental-drain']
    foreach ($role in 'A','B') {
        Wait-LiveSignal $Context "supplemental-final-$role" @{Kind='ConfirmedTick';SourceRole=$role;Tick=$trial.FinalTick}
    }
    # Exact final-tick cursor checks precede Clean. Causal proof uses the separate closed journal.
    foreach ($step in $adapter.FinishSteps) { Stop-LiveRole $Context $step.Role $step.Mode }
    $closed = Resolve-LiveTrialLauncherClosure $Context $adapter.RequiredFinal
    $Context.trialHandoffEvidence.Baselines = Resolve-LiveTrialLauncherBaselines $Context
    $Context.trialHandoffEvidence.observedFinish = $closed.Finish
    $Context.trialHandoffEvidence.authoritySha256 = $closed.AuthoritySha256
    $Context.trialHandoffEvidence.authorityLog = $closed.AuthorityLog
    $Context.trialHandoffEvidence.NormalIdentitySetup = $true
    $Context.trialHandoffEvidence.DeadlinesMet = $true
    $Context.trialHandoffEvidence.gameplayClosure = 'pending independent recipient and gameplay comparison'
    @{Plan=$plan;PlanSha256=$planHash;AnchorSourceTick=$native.Fact.Tick;AnchorLeadTicks=$Context.trialHandoff.Plan.MinimumAnchorLeadTicks}
}

# The digest is a reviewed input. The original fixture/observation owner
# release is required before this mode can enter the native session.
if ($Mode -ieq 'ContactDenial') {
    if ($Mode -cne 'ContactDenial' -or !$ContactDenialFixtureSha256 -or $OrdinaryFullFixtureSelection -or $OrdinaryFullFixtureSha256 -or
        $Variant -or $VariantRegistryFile -or $VariantRegistrySha256 -or $IncompatibleSha256) {
        throw 'ContactDenial requires its own reviewed fixture digest and selection.'
    }
    throw 'ContactDenial is held pending the original fixture and observation owner release.'
}
if ($ContactDenialFixtureSha256 -or $ContactDenialFixtureSelection) {
    throw 'ContactDenial fixture inputs require explicit ContactDenial mode.'
}

$trialSelection = $null
if ($Mode -in 'GameplayZero', 'GameplayImpaired') {
    if ($Variant -or $VariantRegistryFile -or $VariantRegistrySha256 -or $IncompatibleSha256) {
        throw 'Gameplay trial modes require their own matching stage and pins.'
    }
    if (!$PinsFile) { throw 'Gameplay trial requires an explicitly selected pins file.' }
    $trialScenario = (Resolve-Path -LiteralPath $ScenarioFile).ProviderPath
    if ($trialScenario -ine (Join-Path $PSScriptRoot 'scenarios/first-playable.psd1')) {
        throw 'Gameplay trial requires the reviewed first-playable.psd1 input.'
    }
    $trialPins = Import-PowerShellDataFile -LiteralPath $PinsFile
    $trialLabel = if ($PSBoundParameters.ContainsKey('RunLabel')) { $RunLabel }
    $trialSelection = Get-LiveTrialSessionSelection $Mode $trialLabel $trialPins
    $trialRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
    . "$PSScriptRoot/pins.ps1"
    . "$PSScriptRoot/trial-stage.ps1"
    $trialProfile = Get-LiveTrialProfile $trialSelection.Profile $trialRoot
    if ($trialProfile.SupplementalGameplayProfileSha256 -cne $trialSelection.Profile.SupplementalGameplayProfileSha256 -or
        (Get-FileHash -LiteralPath $trialScenario).Hash -cne $trialPins.ScenarioSha256) {
        throw 'Gameplay trial profile or scenario changed from the reviewed pin.'
    }
    $RunLabel = $trialSelection.Label
    throw 'Supplemental gameplay collection is held pending an approved producer and observation route'
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'The first graphical session requires Windows x64'
}
if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    throw 'The first graphical session requires primary role artifacts'
}
$endpoint = $null
if (![Net.IPEndPoint]::TryParse($Bind, [ref]$endpoint) -or
    !$endpoint.Port -or ![Net.IPAddress]::IsLoopback($endpoint.Address)) { throw 'Use an explicit loopback endpoint and port' }

$tools = Split-Path -Parent $PSScriptRoot
. "$tools/workspace.ps1"
. "$PSScriptRoot/session/ordinary-full-selection.ps1"
. "$PSScriptRoot/session/contact-denial-selection.ps1"
. "$PSScriptRoot/session/full-display-fixture-data.ps1"
. "$PSScriptRoot/session/full-display-native-event.ps1"
. "$PSScriptRoot/session/ordinary-full-data-owner.ps1"
. "$PSScriptRoot/session/h11-startup.ps1"
. "$PSScriptRoot/session/h11-collection.ps1"
. "$PSScriptRoot/session/processes.ps1"
. "$PSScriptRoot/session/contact-supervisor-observation.ps1"
. "$PSScriptRoot/session/contact-prospective-scope.ps1"
. "$PSScriptRoot/session/image-leases.ps1"
. "$PSScriptRoot/session/observations.ps1"
. "$PSScriptRoot/session/evidence.ps1"
. "$PSScriptRoot/session/early-movement.ps1"
. "$PSScriptRoot/session/contact-original-setup.ps1"
. "$PSScriptRoot/session/contact-original-retention.ps1"
. "$PSScriptRoot/session/contact-denial-observed-inputs.ps1"
. "$PSScriptRoot/session/contact-denial-observed-route.ps1"
. "$PSScriptRoot/session/contact-original-collection.ps1"
. "$PSScriptRoot/session/contact-denial-post-close.ps1"
$modeIsH11 = $Mode -ceq 'H11'
if ($Mode -ieq 'H11' -and !$modeIsH11) { throw 'H11 selection requires the original exact mode' }
if ($modeIsH11 -and ($env:WRECKSHOP_LIVE_UPDATE_TIMING -cne '1' -or (Test-Path Env:WRECKSHOP_FRAME_CONTROL))) { throw 'H11 requires its separate explicit update timing and no frame control' }
$modeIsVariant = $Mode -eq 'RejoinVariant'
$modeIsEarly = $Mode -eq 'EarlyMovement'
$modeIsProtocol = $Mode -eq 'Protocol'
$modeIsOfflineLocal = $Mode -eq 'OfflineLocal'
$modeIsLaneLimit = $Mode -eq 'LaneLimit'
if ($modeIsLaneLimit -and ((Test-Path Env:WRECKSHOP_LOCAL_QUALIFICATION) -or
    (Test-Path Env:WRECKSHOP_FRAME_CONTROL) -or (Test-Path Env:WRECKSHOP_LIVE_UPDATE_TIMING))) {
    throw 'Lane limit mode requires qualification and diagnostic opt-ins to be absent'
}
$usesEarlyPrefix = $modeIsEarly -or $modeIsProtocol
if ($modeIsOfflineLocal -and (Test-Path Env:WRECKSHOP_LOCAL_QUALIFICATION)) {
    throw 'Offline local mode requires qualification opt-in to be absent'
}
if ($modeIsProtocol -ne [bool]$IncompatibleSha256) { throw 'IncompatibleSha256 is required only in Protocol mode' }
if ($modeIsVariant) {
    if (!$Variant -or !$VariantRegistryFile -or !$VariantRegistrySha256) { throw 'RejoinVariant requires a proof ID, registry file and reviewed SHA-256' }
} elseif ($Variant -or $VariantRegistryFile -or $VariantRegistrySha256) {
    throw 'Variant arguments require RejoinVariant mode'
}
$scenarioPath = (Resolve-Path -LiteralPath $ScenarioFile).ProviderPath
if ($modeIsOfflineLocal -and $scenarioPath -ine (Join-Path $PSScriptRoot 'scenarios/first-playable.psd1')) {
    throw 'Offline local mode requires the pinned first-playable.psd1 input'
}
if ($modeIsLaneLimit -and $scenarioPath -ine (Join-Path $PSScriptRoot 'scenarios/first-playable.psd1')) {
    throw 'Lane limit mode requires the pinned first-playable.psd1 input'
}
if ($modeIsH11 -and $scenarioPath -ine (Join-Path $PSScriptRoot 'scenarios/first-playable.psd1')) { throw 'H11 requires the original stock scenario' }
$hooksPath = (Resolve-Path -LiteralPath $ConnectionHooks).ProviderPath
if (!$PinsFile) { $PinsFile = [IO.Path]::ChangeExtension($scenarioPath, '.pins.psd1') }
$pinsPath = (Resolve-Path -LiteralPath $PinsFile).ProviderPath
$pinsDigest = (Get-FileHash -LiteralPath $pinsPath).Hash
$scenarioDigest = (Get-FileHash -LiteralPath $scenarioPath).Hash
$scenario = Import-PowerShellDataFile -LiteralPath $scenarioPath
$pins = Import-PowerShellDataFile -LiteralPath $pinsPath
if ($pins.ContainsKey('TrialProfile') -and !$trialSelection) { throw 'Trial pins require an explicit gameplay trial mode.' }
$planner = Join-Path $PSScriptRoot 'scenarios/plan.ps1'
if ($scenario.Experience -cne 'movement' -or !$scenario.Steps -or !$scenario.BlankSteps -or !$scenario.BeforeB -or
    $pins.ScenarioSha256 -cne $scenarioDigest -or $pins.PlannerSha256 -cne (Get-FileHash -LiteralPath $planner).Hash -or
    $pins.HookSha256 -cne (Get-FileHash -LiteralPath $hooksPath).Hash -or
    $pins.ProtocolSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
    $pins.SourceSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
    $pins.StageManifestSha256 -cnotmatch '\A[0-9A-F]{64}\z') { throw 'Reviewed source, stage, scenario, planner, protocol or hook pins are missing or differ' }
$h11ReviewedInput=if ($modeIsH11) { Resolve-LiveH11ReviewedInput $pins } else { $null }
$pinTool = Join-Path $PSScriptRoot 'pins.ps1'
& $pinTool -VerifySource -Commit $pins.Commit -ExpectedSourceSha256 $pins.SourceSha256
if ($modeIsVariant) {
    $registryPath = (Resolve-Path -LiteralPath $VariantRegistryFile).ProviderPath
    if ((Get-FileHash -LiteralPath $registryPath).Hash -cne $VariantRegistrySha256) { throw 'Variant registry differs from the reviewed pin' }
    $registry = Import-PowerShellDataFile -LiteralPath $registryPath
    if ($registry.Scope -cne 'windows-live-rejoin-variants' -or !$registry.Variants.ContainsKey($Variant)) { throw 'Unknown variant in the reviewed registry' }
    $replacementReaderPath = Join-Path $PSScriptRoot 'session/replacement.ps1'
    if (!(Test-Path -LiteralPath $replacementReaderPath -PathType Leaf)) { throw 'Missing EV6 replacement observation reader' }
    . $replacementReaderPath
    $reader = Get-Command Read-LiveReplacement -CommandType Function -ErrorAction Stop
    if ($reader.ScriptBlock.File -ne $replacementReaderPath) { throw 'Missing EV6 replacement observation function' }
    . "$PSScriptRoot/scenarios/rejoin.ps1"
    . "$PSScriptRoot/session/variants.ps1"
} else {
    . $planner
}
if ($modeIsProtocol) {
    $protocolEvidencePath = Join-Path $PSScriptRoot 'session/protocol.ps1'
    if (!(Test-Path -LiteralPath $protocolEvidencePath -PathType Leaf)) { throw 'Protocol evidence adapter is unavailable' }
    . $protocolEvidencePath
    . "$PSScriptRoot/session/protocol-run.ps1"
}
if ($modeIsOfflineLocal) {
    . "$PSScriptRoot/session/offline-local.ps1"
    . "$PSScriptRoot/session/offline-local-evidence.ps1"
}

if ($modeIsLaneLimit) {
    $lanePlanner = Join-Path $PSScriptRoot 'scenarios/lane-limit.ps1'
    $laneAdapter = Join-Path $PSScriptRoot 'session/lane-limit.ps1'
    if ($pins.LaneLimitPlannerSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $pins.LaneLimitAdapterSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        (Get-FileHash -LiteralPath $lanePlanner).Hash -cne $pins.LaneLimitPlannerSha256 -or
        (Get-FileHash -LiteralPath $laneAdapter).Hash -cne $pins.LaneLimitAdapterSha256) {
        throw 'Lane limit planner or adapter differs from the reviewed pin'
    }
    . $lanePlanner
    . $laneAdapter
}

$startedAt = [DateTime]::UtcNow
$subject = 'experiences/movement/multiplayer'
if (!$PSBoundParameters.ContainsKey('RunLabel')) {
    if ($modeIsH11) { $RunLabel = 'h11' }
    elseif ($modeIsVariant) { $RunLabel = $Variant }
    elseif ($modeIsEarly) { $RunLabel = 'early-movement' }
    elseif ($modeIsProtocol) { $RunLabel = 'protocol' }
    elseif ($modeIsOfflineLocal) { $RunLabel = 'offline-local' }
    elseif ($modeIsLaneLimit) { $RunLabel = 'lane-limit' }
}
$runId = New-RunId $startedAt @($subject) $RunLabel
$paths = Get-RunPaths $subject
foreach ($directory in $paths.Values) {
    New-Item -ItemType Directory -Path $directory -ErrorAction Stop | Out-Null
}
$temp = Join-Path $paths.testing 'temp'
New-Item -ItemType Directory -Path $temp | Out-Null
$identity = [long]$startedAt.Ticks
$sourceIdentity = [ordered]@{
    commit=$pins.Commit; sha256=$pins.SourceSha256; scope='reviewed product inputs'
    hostOs=[Runtime.InteropServices.RuntimeInformation]::OSDescription
    target='x86_64-pc-windows-gnullvm'; features='client default and server only, separate builds'
}
$invocation = @('tools/live/session.ps1','-Mode',$Mode)
if ($modeIsVariant) { $invocation += @('-Variant',$Variant) }
if ($modeIsProtocol) { $invocation += @('-IncompatibleSha256',$IncompatibleSha256.ToUpperInvariant()) }
$receipt = New-RunReceipt $subject $invocation
$receipt.build.role = if ($modeIsH11) { 'headless server, supervised worker and original graphical client A for dedicated H11' }
    elseif ($modeIsVariant) { 'headless server, supervised worker, original and replacement graphical clients' }
    elseif ($modeIsProtocol) { 'headless server, supervised worker, two ordinary clients and one incompatible diagnostic client' }
    else { 'headless server, supervised worker, graphical clients A and B' }
$receipt.build.artifacts = $pins.ArtifactSha256
$receipt.required = @('artifacts')
$context = @{
    runId=$runId; paths=$paths; temp=$temp; identity=$identity
    processSeed=$identity; timeoutSeconds=$TimeoutSeconds; clock=[Diagnostics.Stopwatch]::StartNew()
    active=@{}; cursors=@{}; children=[Collections.Generic.List[object]]::new()
    workers=[Collections.Generic.List[object]]::new(); phases=[Collections.Generic.List[object]]::new()
    controls=[Collections.Generic.List[object]]::new(); hookEvents=[Collections.Generic.List[object]]::new()
    workerInterruption=$null; launchAttempt=$null; mode=$Mode
}
if ($modeIsProtocol) {
    $context.protocol = @{status='unavailable'; expectedImageSha256=$IncompatibleSha256.ToUpperInvariant()}
}
$fullControlTiming = if ($Mode -ceq 'Full' -and $env:WRECKSHOP_FULL_PHASE_TIMING -ceq '1') {
    @{rows=[Collections.Generic.List[object]]::new(); dropped=0}
}
$fullControlFailure = $null
function Add-FullControlTiming($Timing, [Diagnostics.Stopwatch]$Clock, [int]$Step, [string]$Phase,
    [Nullable[long]]$Tick, [Nullable[long]]$BeforeTick) {
    if ($null -eq $Timing) { return }
    try {
        if ($Timing.rows.Count -ge 128) { $Timing.dropped++; return }
        $Timing.rows.Add(@{step=$Step; phase=$Phase; elapsedTicks=$Clock.ElapsedTicks; tick=$Tick; beforeTick=$BeforeTick})
    } catch {
        # Optional diagnostics cannot replace an ordinary caller error.
    }
}
$failure = $null
$planDigest = $null
$variantCollection = $null
$stage = 'staging'
try {
    $stageArguments = Get-LiveSessionStageArguments $paths.testing $pins.ArtifactSha256.module $trialSelection
    $staged = & (Join-Path $PSScriptRoot 'stage.ps1') @stageArguments
    $context.images = @{client=$staged.Client; server=$staged.Server; worker=$staged.Worker}
    $context.artifacts = $pins.ArtifactSha256
    $stageIdentity = & {
        . $pinTool
        $stageRoles = [ordered]@{ client=$staged.Client; server=$staged.Server; worker=$staged.Worker }
        $pinStageOptions = @{}
        if ($trialSelection) {
            . "$PSScriptRoot/trial-stage.ps1"
            $trialRoute = Get-LiveTrialRoute (Join-Path $root '.data/build') $trialSelection.Mode (Split-Path -Leaf $paths.testing)
            $pinStageOptions.Add('TrialRoute', $trialRoute)
        }
        $observedStage = Get-LivePinStage $root $staged.Manifest $stageRoles @pinStageOptions
        Assert-LiveProjectIdentity $observedStage.ProjectIdentity $pins.ProtocolSha256
        $observedStage
    }
    Assert-LiveSessionStage $pins $stageIdentity $context.images $root
    $manifestDigest = $stageIdentity.ManifestSha256
    $receipt.build.artifacts = $context.artifacts
    if ($modeIsProtocol) {
        $stage = 'protocol diagnostic pins'
        . "$PSScriptRoot/roles.ps1"
        $context.images.incompatible = (Get-LiveRolePaths).IncompatibleClient
        $context.artifacts = $pins.ArtifactSha256.Clone()
        $context.artifacts.incompatible = $context.protocol.expectedImageSha256
        if ($context.artifacts.incompatible -cin @($pins.ArtifactSha256.Values) -or
            (Get-FileHash -LiteralPath $context.images.incompatible).Hash -cne $context.artifacts.incompatible) {
            throw 'Protocol incompatible executable differs from its separate reviewed image pin'
        }
        $diagnosticProject = & {
            . $pinTool
            if (!(Get-Command Get-LiveProjectIdentity).Parameters.ContainsKey('Schema')) {
                throw 'Protocol schema 2 staged identity computation is unavailable'
            }
            Get-LiveProjectIdentity -MovementRoot $staged.MovementRoot -VerifiedFiles $stageIdentity.Files -Schema 2
        }
        if ($diagnosticProject.Schema -ne 2 -or $diagnosticProject.ProtocolSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
            $diagnosticProject.ProtocolSha256 -ceq $pins.ProtocolSha256) { throw 'Protocol schema 2 staged project identity differs' }
        $context.protocol.projectSha256 = $diagnosticProject.ProtocolSha256
        $receipt.build.artifacts = $context.artifacts
    }

    $stage = 'reviewed image leases'
    Open-LiveRoleImageLeases $context
    $stage = 'approved hook initialization'
    if ((Get-FileHash -LiteralPath $hooksPath).Hash -cne $pins.HookSha256) { throw 'Approved hook changed before initialization' }
    $context.hooks = & $hooksPath
    $hookNames = @('Prepare','Issue','Cleanup')
    if ($modeIsProtocol) { $hookNames += 'PublishProtocolRefusal' }
    if ($Mode -eq 'Full' -and @($scenario.Steps | Where-Object Action -CEQ 'Control').Count) { $hookNames += 'Control' }
    foreach ($name in $hookNames) {
        if ($context.hooks -isnot [Collections.IDictionary] -or $context.hooks[$name] -isnot [scriptblock]) {
            throw "Missing approved launcher hook: $name"
        }
    }
    $context.hookContext = @{
        serverProgram=$staged.Server; endpoint=$endpoint.ToString(); scratchDirectory=$paths.testing
        workingDirectory=$staged.MovementRoot; clock=$context.clock; timeoutSeconds=$TimeoutSeconds
    }
    $OrdinaryFullFixtureSelection = Resolve-LiveOrdinaryFullExplicitSelection $Mode $pins.ScenarioSha256 $OrdinaryFullFixtureSha256 $OrdinaryFullFixtureSelection
    if ($OrdinaryFullFixtureSelection -and $scenarioPath -ine (Join-Path $PSScriptRoot 'scenarios/first-playable.psd1')) { throw 'Explicit Full fixture requires the original first-playable scenario' }
    $d29StartupReview=Resolve-LiveD29StartupReview $Mode $pins $OrdinaryFullFixtureSelection
    $reviewedD29Case=if($null -ne $d29StartupReview){$d29StartupReview.Case}else{$null}
    $context.FullDisplayStartupData = New-LiveOrdinaryFullStartupData $context $pins $OrdinaryFullFixtureSelection
    $null=Bind-LiveD29StartupReview $context $d29StartupReview
    $context.ContactDenialStartupData = $null
    if ($modeIsH11) {
        $context.hookContext.mode='H11'
        Initialize-LiveH11OriginalSetup $context $pins $h11ReviewedInput
    }
    if ($Mode -ceq 'ContactDenial') {
        # The pre-start hold above remains active. These public declarations
        # and original selection inputs are for the existing supervised owner.
        . "$PSScriptRoot/scenarios/contact-denial.ps1"
        . "$PSScriptRoot/scenarios/contact-denial-fixture.ps1"
        foreach ($module in 'trial-anchor.ps1','replacement.ps1','contact-denial-peer-registration.ps1','contact-denial-prefix.ps1') {
            . (Join-Path $PSScriptRoot "session/$module")
        }
        if($ContactDenialFixtureSelection){throw 'Original setup must come from the successful owned preparation and reviewed pins.'}
        $context.ContactDenialSetupReview=Get-LiveContactDenialSetupReview $pins $ContactDenialFixtureSha256
        $context.hookContext.mode='ContactDenial';$context.hookContext.runId=$context.runId
        $context.hookContext.run=$context.identity;$context.hookContext.session=$context.identity
    }
    [void](Start-LiveContactSupervisorObservation $context)
    $prepare = @{operation='Prepare';status='started';utc=[DateTime]::UtcNow.ToString('o')}
    $context.hookEvents.Add($prepare)
    try { $sessionDirectory = & $context.hooks.Prepare $context.hookContext }
    catch {
        $prepare.status = 'failed'
        $category=$context.hookContext.startupFailureCategory
        $prepare.failureCategory=if ($category -is [string] -and $category -cin @(
            'preparation-check-failed','child-start-failed','child-handoff-failed','child-wait-failed',
            'child-deadline-exceeded','child-output-failed','child-refused')) { $category } else { 'preparation-unclassified' }
        throw 'Approved session preparation failed'
    }
    finally { $prepare.finishedUtc = [DateTime]::UtcNow.ToString('o') }
    $prepare.status = 'returned'
    if ($sessionDirectory -isnot [string] -or ![IO.Path]::IsPathFullyQualified($sessionDirectory)) {
        $prepare.status = 'invalid-result'
        throw 'Approved preparation did not return one opaque directory path'
    }
    $context.hookContext.sessionDirectory = $sessionDirectory
    if($Mode -ceq 'ContactDenial') {
        $context.ContactDenialPreparationReturned=$true
        $original=New-LiveContactDenialOriginalSetup $context
        $vectorPath=Join-Path $PSScriptRoot '../tests/multiplayer/contact-denial/expected.psd1'
        $vectorBytes=[IO.File]::ReadAllBytes($vectorPath)
        $prospectiveOriginal=Initialize-LiveContactDenialProspectiveScope $context $original
        $null=Initialize-LiveContactDenialPublicMode $context $ContactDenialFixtureSha256 $vectorBytes $prospectiveOriginal
        Bind-LiveContactDenialProspectiveCorrelation $context
        [void](Start-LiveContactSupervisorObservation $context)
    }
    $prepare.status = 'directory-returned'
    if ($context.FullDisplayStartupData) {
        if (!$context.hookContext.OrdinaryFullDisplay) { $context.hookContext.OrdinaryFullDisplay = @{} }
        $existingSelection = $context.hookContext.OrdinaryFullDisplay.Selection
        if ($existingSelection) {
            if ($existingSelection.Count -ne 5 -or $existingSelection.Mode -isnot [string] -or $existingSelection.ScenarioSha256 -isnot [string]) { throw 'Existing original Full setup has invalid typed metadata' }
            foreach ($number in 'Run','Session','HostProcess') {
                if (($existingSelection[$number] -isnot [int] -and $existingSelection[$number] -isnot [long]) -or $existingSelection[$number] -le 0) { throw 'Existing original Full setup has invalid native scope' }
            }
            foreach ($field in 'Mode','ScenarioSha256','Run','Session','HostProcess') {
                if ($existingSelection[$field] -cne $context.FullDisplayStartupData.Selection[$field]) { throw 'Existing original Full setup contradicts explicit selection' }
            }
        }
        $context.hookContext.OrdinaryFullDisplay.Selection = $context.FullDisplayStartupData.Selection
        if ($context.hookContext.OrdinaryFullDisplay.Submit) { throw 'Original Full data callback already supplied' }
        $context.hookContext.OrdinaryFullDisplay = New-LiveOrdinaryFullDisplayOwner $context $pins
    }

    $stage = 'host readiness'
    $hostArguments = @('--host','movement',$endpoint.ToString(),$sessionDirectory)
    if ($trialSelection) {
        foreach ($module in 'trial-anchor.ps1','trial-application-plan.ps1','retained-trial-plan.ps1','trial-selection.ps1','trial-handoff.ps1','managed-trial-observers.ps1','trial-public-finish.ps1','trial-launcher-closure.ps1') {
            . "$PSScriptRoot/session/$module"
        }
        . "$PSScriptRoot/scenarios/supplemental-gameplay.ps1"
        . "$PSScriptRoot/trace.ps1"
        Assert-LiveTrialLauncherCompanions
        $hostArguments = @('--gameplay-fixture',$trialSelection.Mode,'Host','--') + $hostArguments
    }
    $ordinaryFullOwner = $context.hookContext.OrdinaryFullDisplay
    if ($null -ne $ordinaryFullOwner) {
        . "$PSScriptRoot/session/full-display-binding.ps1"
        $context.FullDisplaySelection = Confirm-LiveFullDisplayStartup $context $ordinaryFullOwner $pins.ScenarioSha256
    }
    Start-LiveRole $context Host 1 $hostArguments $staged.MovementRoot
    Wait-LiveSignal $context 'host-ready' @{Kind='HostReady'; SourceRole='Host'}
    if ($Mode -eq 'Full') {
        $stage = 'blank smoke'
        $blank = @($scenario.BlankSteps)
        if ($blank.Count -ne 3 -or ($blank.Action -join '|') -cne 'Start|Wait|Stop' -or
            @($blank | Where-Object Role -CNE 'Blank').Count -or $blank[0].Attempt -ne 1 -or
            $blank[2].Attempt -ne 1 -or $blank[2].Mode -cne 'Clean' -or $blank[1].Signal -cne 'blank-menu-camera') {
            throw 'The frozen blank prerequisite needs its own client and clean stop'
        }
        $blankClock = [Diagnostics.Stopwatch]::StartNew()
        Start-LiveRole $context Blank $blank[0].Attempt @() $staged.BlankRoot
        [ordered]@{runId=$runId;sessionId=$identity;process=$context.active.Blank.record.identity;pid=$context.active.Blank.record.pid;frameDirectory=$context.active.Blank.record.frameDirectory} |
            ConvertTo-Json | Set-Content -LiteralPath (Join-Path $paths.validation 'blank-process.json') -Encoding utf8
        Wait-LiveSignal $context $blank[1].Signal @{Kind='BlankMenuCamera'; SourceRole='Blank'} -Seconds 90 -Timer $blankClock
        Stop-LiveRole $context Blank $blank[2].Mode
    }

    if($modeIsH11) {
        $stage='dedicated original H11 collection'
        $h11Original=Invoke-LiveH11OriginalCollection $context $scenario $pins
        $plan=$h11Original.Plan
        $planDigest=$h11Original.PlanSha256
        $anchorSource=$h11Original.AnchorSourceTick
        $anchorLeadTicks=$h11Original.AnchorLeadTicks
        $anchorTick=$h11Original.AnchorTick
    } elseif($Mode -ceq 'ContactDenial') {
        $stage='original selected observation collection'
        $originalContact=Invoke-LiveContactOriginalCollection $context
        $plan=$originalContact.Plan
        $anchorSource=$originalContact.AnchorSourceTick
        $anchorLeadTicks=$originalContact.AnchorLeadTicks
        $anchorTick=$originalContact.AnchorTick
    } elseif ($trialSelection) {
        $stage = 'selected trial collection'
        $selectionRun = Invoke-LiveSessionTrialAfterHost $root $context $pins $stageIdentity
        $plan = $selectionRun.Plan
        $planDigest = $selectionRun.PlanSha256
        $anchorSource = $selectionRun.AnchorSourceTick
        $anchorLeadTicks = $selectionRun.AnchorLeadTicks
        $anchorTick = $plan.AnchorTick
    } else {
    $stage = 'authority anchor'
    $anchorSource = Wait-LiveAnchorSource $context
    Assert-LiveTime $context
    $minimumLaunchLead = if ($modeIsVariant) { 1500 } else { 2700 }
    $anchorLeadTicks = [Math]::Max($minimumLaunchLead, [int]$scenario.MinimumAnchorLeadTicks)
    $anchorTick = [long]$anchorSource + $anchorLeadTicks
    if ($modeIsVariant) {
        $stage = 'rejoin variant collection'
        $plan = New-LiveRejoinPlan -Registry $registry -ProofId $Variant -AnchorTick $anchorTick -ScratchDirectory $paths.testing
        $handlers = New-LiveRejoinLifecycle -Context $context -Plan $plan -ProofId $Variant `
            -RegistryFile $registryPath -RegistrySha256 $VariantRegistrySha256 `
            -StartOwned { param($ctx,$step,$role)
                Start-LiveSessionClient $ctx $role $step.Player $step.Attempt $step.Script $step.ScriptSha256
            } -ReadReplacement { param($sources,$step) Read-LiveReplacement -Sources $sources -Step $step }
        $planDigest = $context.rejoin.PlanSha256
        Invoke-LiveRejoinPlan -Plan $plan -Context $context -Lifecycle $handlers
    } else {
        # Daybreak supplies the verified case before Prepare and leaves it null
        # for the original launcher route.
        $d29Projection = $null
        if ($Mode -ceq 'Full' -and $null -ne $reviewedD29Case) {
            . "$PSScriptRoot/scenarios/d29-plan.ps1"
            . "$PSScriptRoot/session/d29-control-exercise.ps1"
            $planInputs = @{Pins=$pins; ScratchDirectory=$paths.testing; AnchorTick=$anchorTick}
            $d29Projection = New-LiveD29ScenarioProjection -ReviewedCase $reviewedD29Case @planInputs
            $plan = $d29Projection.Plan
        } else {
            $plan = New-LiveScenarioPlan -Scenario $scenario -Pins $pins -ScratchDirectory $paths.testing -AnchorTick $anchorTick
        }
        if ($plan.AnchorTick -ne $anchorTick) { throw 'Scenario planner did not bind the observed anchor' }
        if ($usesEarlyPrefix) { $plan = Select-LiveEarlyMovementPlan $plan $scenario $paths.testing }
        if ($modeIsProtocol) { $plan = Select-LiveProtocolPlan $plan }
        if ($modeIsOfflineLocal) {
            $plan = Select-LiveOfflineLocalPlan $plan $scenario $paths.testing
            $context.offlineLocal = Get-LiveOfflineLocalWindow $plan $anchorTick
        }
        if ($modeIsLaneLimit) {
            $plan = Select-LiveLaneLimitPlan $plan
            $context.laneLimit = $plan.LaneLimit
            $context.laneLimitClients = @{}
        }
        $useFullDisplayBinding = $Mode -ceq 'Full' -and (!$d29Projection -or $d29Projection.Case -ceq 'FullDisplay')
        if ($useFullDisplayBinding) {
            . "$PSScriptRoot/scenarios/full-display.ps1"
            . "$PSScriptRoot/session/protocol.ps1"
            . "$PSScriptRoot/session/viewer-display.ps1"
            . "$PSScriptRoot/session/full-viewer-display.ps1"
            . "$PSScriptRoot/session/full-display-binding.ps1"
            if ($d29Projection) {
                # Binding derives the native schedule from the original 46-step
                # basis. Execution and the receipt keep the selected 44 steps.
                $fullDisplayBindingPlan = $d29Projection.OriginalPlan.Clone()
                $fullDisplayBindingPlan.FullDisplay = $d29Projection.PublicSchedule
            } else {
                $plan.FullDisplay = New-LiveFullDisplaySchedule -Plan $plan -AnchorTick $anchorTick
                $fullDisplayBindingPlan = $plan
            }
        }
        $planDigest = Write-LiveMaterializedPlan $plan $paths.validation
        $roleAttempts = @{A=1; B=1; BClean=2; BCrash=3}
        if ($modeIsProtocol) { $roleAttempts.B = 2 }
        if ($modeIsOfflineLocal -or $modeIsLaneLimit) { $roleAttempts = @{A=1; B=1} }
        $startedRoles = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $stepNumber = 0
        foreach ($step in $plan.Steps) {
            $stepNumber++
            if ($stepNumber -le 2) {
                if ($step.Role -cne 'Host' -or ($stepNumber -eq 1 -and $step.Action -cne 'Start') -or
                    ($stepNumber -eq 2 -and ($step.Action -cne 'Wait' -or $step.Signal -cne 'host-ready'))) {
                    throw 'Materialized sequence does not begin host-first'
                }
                continue
            }
            $stage = "scenario step $stepNumber"
            if ($fullControlTiming -and $step.Action -ceq 'Control') {
                $fullControlFailure = 'preflight-failed'
                Add-FullControlTiming $fullControlTiming $context.clock $stepNumber 'preflight-entered'
            }
            Assert-LiveTime $context
            $role = $step.Role
            switch -CaseSensitive ($step.Action) {
                ProbeProtocol {
                    if (!$modeIsProtocol -or $role -cne 'Incompatible' -or $step.Attempt -ne 1) { throw 'Unexpected protocol diagnostic step' }
                    Invoke-LiveProtocolProbe $context $plan.Signals['b-first-join'].ByTick
                }
                Start {
                    $context.launchAttempt = @{role=$role; attempt=$step.Attempt; substep='validate-planned-role'}
                    if (!$roleAttempts.ContainsKey($role) -or [int]$step.Attempt -ne $roleAttempts[$role] -or
                        !$startedRoles.Add($role)) { throw 'Unexpected role or repeated attempt' }
                    if ($role -ceq 'A') {
                        $context.launchAttempt.substep = 'read-pre-issue-authority-tick'
                        $current = Get-LiveHostTick $context
                        if ($null -eq $current) {
                            $context.launchAttempt.reason = 'no-complete-authority-tick'
                            throw 'No complete observed authority tick before A'
                        }
                        $context.launchAttempt.authorityTick = $current
                        $context.launchAttempt.substep = 'verify-pre-issue-anchor'
                        if ($current -ge $anchorTick) {
                            $context.launchAttempt.reason = 'anchor-expired'
                            throw 'Anchor expired before A could start'
                        }
                    } else {
                        $context.launchAttempt.substep = 'verify-observed-a-checkpoint'
                        if (!@($context.phases | Where-Object { $_.signal -ceq $plan.BeforeB -and $_.role -ceq 'A' }).Count) {
                            throw 'B is waiting for the observed A movement checkpoint'
                        }
                    }
                    $context.launchAttempt.substep = 'verify-prior-attempt-stopped'
                    if ($modeIsProtocol -and $role -ceq 'B' -and $context.protocol.status -cne 'observed-pending-comparison') {
                        throw 'Protocol diagnostic barrier must precede ordinary B'
                    }
                    if ($role -cne 'A' -and @($context.active.Keys | Where-Object { $_ -cin @('B','BClean','BCrash') }).Count) {
                        throw 'Prior B attempt is still running'
                    }
                    $context.launchAttempt.substep = 'verify-crash-retirement-barrier'
                    if ($role -ceq 'BCrash' -and !@($context.phases | Where-Object {
                        $_.signal -ceq 'b-crash-away' -and $_.peerRetirement.role -ceq 'BClean' -and $_.peerRetirement.attempt -eq 2
                    }).Count) { throw 'Peer retirement and the away checkpoint must precede the next B attempt' }
                    $player = if ($role -ceq 'A') { 'A' } else { 'B' }
                    if ($modeIsProtocol -and $role -ceq 'B') {
                        Assert-LiveProtocolBStartWindow $context $plan.Signals['b-first-join'].ByTick
                    }
                    Start-LiveSessionClient $context $role $player $step.Attempt $step.Script $step.ScriptSha256
                }
                Wait {
                    if ($step.Signal -cnotin $plan.Signals.Keys) { throw 'Scenario wait selector is missing' }
                    if ($step.Signal -ceq 'b-crash-away' -and $plan.Signals[$step.Signal].Kind -cne 'ConfirmedTickAfterPeerExpiry') {
                        throw 'Peer retirement prerequisite is missing from the crash-away selector'
                    }
                    $signal = $plan.Signals[$step.Signal]
                    if ($modeIsProtocol -and $step.Signal -ceq 'b-first-join' -and
                        ($role -cne 'B' -or $signal.Kind -cne 'FirstBaseline' -or $signal.SourceRole -cne 'B' -or
                         $signal.Attempt -ne 2 -or $context.active.B.record.role -cne 'B' -or
                         $context.active.B.record.attempt -ne $signal.Attempt -or !$context.active.B.record.identity)) {
                        throw 'Protocol B baseline selector does not match the active ordinary attempt'
                    }
                    if ($role -ceq 'A' -and $signal.Kind -ceq 'ConfirmedTick') {
                        # A may be ready immediately. Reserve only the unelapsed
                        # pre-session lead, then keep the ordinary watchdog.
                        $waitSeconds = Get-LivePreStartWaitSeconds (Get-LiveHostTick $context) $anchorTick
                        Wait-LiveSignal $context $step.Signal $signal -Seconds $waitSeconds
                    } else {
                        Wait-LiveSignal $context $step.Signal $signal
                    }
                    if ($useFullDisplayBinding -and $step.Signal -ceq 'b-first-join') {
                        $context.FullDisplayBinding = Wait-LiveFullDisplayBinding $context $fullDisplayBindingPlan $anchorSource $anchorLeadTicks
                        $context.FullDisplayRequest = New-LiveFullDisplayApplicationRequest $context.FullDisplayBinding $pins.ScenarioSha256
                        if ($context.FullDisplaySelection) {
                            $context.FullDisplaySubmission = Submit-LiveFullDisplaySessionRequest $context $context.FullDisplayBinding $ordinaryFullOwner.Submit
                        }
                    }
                    if ($fullControlTiming -and $stepNumber -lt $plan.Steps.Count -and
                        $plan.Steps[$stepNumber].Action -ceq 'Control' -and $context.phases.Count -gt 0 -and
                        $context.phases[-1]['signal'] -ceq $step.Signal) {
                        Add-FullControlTiming $fullControlTiming $context.clock ($stepNumber + 1) 'marker-consumed' $context.phases[-1]['tick']
                    }
                    if ($modeIsOfflineLocal -and $step.Signal -ceq 'offline-settled') {
                        $context.offlineLocal.refusal = Wait-LiveOfflineLocalRefusal $context
                    }
                    if ($modeIsOfflineLocal -and $step.Signal -ceq $plan.BeforeB) {
                        $holding = Read-LiveEarlyClientSample $context $step.Signal $plan.Expected[$step.Signal]
                        if (!$holding.owner) { throw 'Offline local A holding checkpoint has no observed owner' }
                    }
                    if ($modeIsLaneLimit -and $step.Signal -cin @('lane-a-baseline','lane-a-owned','lane-b-baseline')) {
                        Confirm-LiveLaneLimitClientPhase $context $step.Signal
                    }
                    if ($usesEarlyPrefix -and $step.Signal -ceq 'a-exit') {
                        $null = Read-LiveEarlyClientSample $context 'a-exit' $plan.Expected['a-exit']
                    }
                    if ($modeIsProtocol -and $step.Signal -ceq 'b-first-join') {
                        $baselineTick = $context.phases[-1].tick
                        if ($baselineTick -lt $context.protocol.after.tick) { throw 'Protocol B baseline precedes the post-refusal A sample' }
                        if ($baselineTick -gt $context.protocol.after.tick) {
                            Wait-LiveSignal $context 'protocol-a-at-b-baseline' @{SourceRole='A';Kind='ConfirmedTick';Tick=$baselineTick}
                        }
                    }
                }
                Control {
                    $limit = [long]$step.BeforeTick
                    $now = Get-LiveHostTick $context
                    if ($fullControlTiming) {
                        Add-FullControlTiming $fullControlTiming $context.clock $stepNumber 'preflight-observed' $now $limit
                    }
                    if ($step.Provider -cne 'Daybreak' -or !$limit -or $null -eq $now -or $now -ge $limit) { throw 'Protected control provider or deadline is invalid' }
                    if ($step.Control -ceq 'worker-interrupted') { Start-LiveWorkerInterruptionObservation $context }
                    if ($fullControlTiming) {
                        $fullControlFailure = 'call-failed'
                        Add-FullControlTiming $fullControlTiming $context.clock $stepNumber 'call-entered'
                    }
                    $proof = & $context.hooks.Control $context.hookContext $step.Control $limit
                    if ($fullControlTiming) {
                        $fullControlFailure = 'return-rejected'
                        Add-FullControlTiming $fullControlTiming $context.clock $stepNumber 'call-returned'
                    }
                    if ($proof.Control -cne $step.Control -or !$proof.EvidenceId -or
                        ($proof.Tick -isnot [long] -and $proof.Tick -isnot [int]) -or $proof.Tick -lt $now -or $proof.Tick -ge $limit) {
                        throw 'Approved protected control did not supply timely observed proof'
                    }
                    $hostRecord = $context.active.Host.record
                    if ($fullControlTiming) {
                        $fullControlFailure = 'public-validation-failed'
                        Add-FullControlTiming $fullControlTiming $context.clock $stepNumber 'public-validation-entered'
                    }
                    $controlEvidence = Confirm-LivePublicControlReceipt $context $hostRecord $step $proof $now
                    $context.controls.Add($controlEvidence)
                    if ($fullControlTiming) {
                        $fullControlFailure = $null
                        Add-FullControlTiming $fullControlTiming $context.clock $stepNumber 'public-validation-accepted'
                    }
                    if ($step.Control -ceq 'worker-interrupted') {
                        $context.workerInterruption.controlTick = $proof.Tick
                        $context.workerInterruption.evidenceId = $proof.EvidenceId
                    }
                }
                Stop {
                    if ($modeIsLaneLimit -and $role -ceq 'B') {
                        Assert-LiveLaneLimitStopWindow $context $plan
                    }
                    if ($modeIsOfflineLocal -and !$context.offlineLocal.refusal) {
                        throw 'Offline local stop requires the observed B refusal and settled window'
                    }
                    if ($step.Mode -cnotin @('Clean','Crash') -or ($role -ceq 'Host' -and
                        ($step.Mode -cne 'Clean' -or $context.active.Count -ne 1))) { throw 'Invalid stop ordering' }
                    if ($role -cne 'Host' -and (!$context.active.ContainsKey($role) -or
                        $context.active[$role].record.attempt -ne $step.Attempt)) { throw 'Wrong active client attempt to stop' }
                    if ($step.BeforeTick) {
                        $now = Get-LiveHostTick $context
                        if ($null -eq $now -or $now -ge $step.BeforeTick) { throw 'Client stop deadline elapsed' }
                    }
                    $stopping = $context.active[$role].record
                    Stop-LiveRole $context $role $step.Mode $step.BeforeTick
                    if ($step.BeforeTick) {
                        $now = Get-LiveHostTick $context
                        if ($null -eq $now -or $now -ge $step.BeforeTick) { throw 'Client stop exceeded its planned tick' }
                        if ($step.Mode -ceq 'Crash') { $stopping.crashObservedTick = $now }
                    }
                }
                default { throw 'Unknown materialized action' }
            }
        }
        $expectedRoleCount = if ($usesEarlyPrefix -or $modeIsOfflineLocal -or $modeIsLaneLimit) { 2 } else { 4 }
        if ($startedRoles.Count -ne $expectedRoleCount) { throw 'Incomplete session role inventory' }
    }
    }
    if ($context.active.Count -or !$context.workers.Count -or
        !(Test-Path -LiteralPath (Join-Path $paths.logs 'worker.log') -PathType Leaf)) { throw 'Incomplete session role or worker evidence' }
    $stage = 'native stop and trace evidence'
    foreach ($child in $context.children) {
        if ($child.record.role -ceq 'Host') {
            $child.record.authorityEvidence = Confirm-LiveAuthorityEvidence $context $child.record
        } elseif ($child.record.role -cne 'Incompatible') {
            $child.record.visual = Get-LiveVisualEvidence $context $child
            $requiredFrame = if ($child.record.role -ceq 'Blank') { 'blank.png' } else { 'movement.png' }
            if ($requiredFrame -cnotin $child.record.visual.frames.name) {
                throw "Missing joined framebuffer readback for $($child.record.role)"
            }
        }
        if (!(Test-Path -LiteralPath (Join-Path $paths.logs $child.record.trace) -PathType Leaf)) {
            throw "Missing recorder output for $($child.record.role)"
        }
    }
    if ($usesEarlyPrefix) {
        $stage = 'early movement evidence'
        $context.earlyMovement = Confirm-LiveEarlyMovement $context $plan
    }
    if ($modeIsOfflineLocal) {
        $stage = 'offline local authority collection'
        $context.offlineLocal.authority = Confirm-LiveOfflineLocalAuthority $context $plan
    }
    if ($modeIsProtocol) {
        $stage = 'protocol evidence comparison'
        if ((Get-FileHash -LiteralPath (Join-Path $paths.validation 'protocol-refusal.json')).Hash -cne $context.protocol.refusalSha256) {
            throw 'Protocol public refusal receipt changed during collection'
        }
        $context.protocol.comparison = Confirm-LiveProtocolEvidence -Context $context -Refusal $context.protocol.refusal `
            -CompatibleSha256 $pins.ProtocolSha256 -IncompatibleSha256 $context.protocol.projectSha256
        if (!$context.protocol.comparison) { throw 'Protocol evidence comparison returned no result' }
        $context.protocol.status = 'compared'
    }
    $stage = 'session input recheck'
    if ((Get-FileHash -LiteralPath $staged.Manifest).Hash -cne $manifestDigest -or
        (Get-FileHash -LiteralPath $scenarioPath).Hash -cne $scenarioDigest -or
        (Get-FileHash -LiteralPath $pinsPath).Hash -cne $pinsDigest -or
        (Get-FileHash -LiteralPath (Join-Path $paths.validation 'materialized-plan.json')).Hash -cne $planDigest) {
        throw 'Session inputs changed during collection'
    }
    if ($modeIsVariant -and (Get-FileHash -LiteralPath $registryPath).Hash -cne $VariantRegistrySha256) {
        throw 'Variant registry changed during collection'
    }
    if ($modeIsProtocol -and (Get-FileHash -LiteralPath $context.images.incompatible).Hash -cne $context.artifacts.incompatible) {
        throw 'Protocol diagnostic image changed during collection'
    }
    if ($modeIsLaneLimit -and ((Get-FileHash -LiteralPath $lanePlanner).Hash -cne $pins.LaneLimitPlannerSha256 -or
        (Get-FileHash -LiteralPath $laneAdapter).Hash -cne $pins.LaneLimitAdapterSha256)) {
        throw 'Lane limit planner or adapter changed during collection'
    }
    foreach ($step in $plan.Steps) {
        if ($step.Action -ceq 'Start' -and $step.Script -and
            (Get-FileHash -LiteralPath $step.Script).Hash -cne $step.ScriptSha256) {
            throw 'A materialized client input changed during collection'
        }
    }
    foreach ($input in $stageIdentity.Files) {
        if ((Get-FileHash -LiteralPath (Join-Path $staged.StageDirectory $input.Path)).Hash -cne $input.Sha256) {
            throw 'A staged input changed during collection'
        }
    }
    & $pinTool -VerifySource -Commit $pins.Commit -ExpectedSourceSha256 $pins.SourceSha256 -DiagnosticSourceInputs $pins.SourceInputs
} catch {
    if ($fullControlFailure) {
        Add-FullControlTiming $fullControlTiming $context.clock $stepNumber $fullControlFailure
    }
    $failure = "Session stopped at $stage"
    if ($context.launchAttempt) {
        $attempt = $context.launchAttempt
        Set-LiveLaunchFailureKind $attempt $_.Exception
        $failure = "$failure ($($attempt.role) attempt $($attempt.attempt), $($attempt.substep))"
    } elseif ((Test-LiveRoleFailureMessage $_.Exception.Message) -or
        $_.Exception.Message -match '^(Missing observed phase|Session deadline|Missing recorder output|Missing approved launcher hook|Observation passed|Missing joined framebuffer|Authority capture|Host requested|Peer retirement|Variant |Replacement |Early movement |Protocol |Control evidence |Offline local |Lane limit )') {
        $failure = $_.Exception.Message
    }
} finally {
    $cleanupErrors = @()
    try { Find-LiveWorker $context }
    catch { $cleanupErrors += 'Could not verify the current worker during teardown' }
    $cleanupErrors += @(Complete-LiveRoleTeardown $context)
    $context.ContactSupervisorRawResult = Close-LiveContactSupervisorObservation $context
    $context.ContactOriginalScopeRawResult = Get-LiveContactOriginalScopeObservation $context
    Close-LiveContactDenialProspectiveSource $context
    if (!$failure -and !$cleanupErrors.Count -and $context.FullDisplaySelection) {
        try {
            . "$PSScriptRoot/trace.ps1"
            . "$PSScriptRoot/session/full-display-review.ps1"
            $context.FullDisplayApplication = Confirm-LiveFullDisplaySessionClosure $context
        } catch {
            $failure = 'Full display application did not verify after original Host closure'
        }
    }
    if ($context.Contains('FullFixtureDataRelease') -and $context.FullFixtureDataRelease -is [scriptblock]) {
        try { $null = & $context.FullFixtureDataRelease } catch { $cleanupErrors += 'Ordinary Full data owner release did not complete' }
    }
    if ($prepare -and $context.hookContext -and $context.hooks.Cleanup -is [scriptblock]) {
        $cleanup = @{operation='Cleanup';status='started';utc=[DateTime]::UtcNow.ToString('o')}
        $context.hookEvents.Add($cleanup)
        try {
            $null = & $context.hooks.Cleanup $context.hookContext
            $cleanup.status = 'returned'
        } catch {
            $cleanup.status = 'failed'
            $cleanupCategory=$context.hookContext.cleanupFailureCategory
            $cleanup.failureCategory=if ($cleanupCategory -is [string] -and $cleanupCategory -cin @(
                'cleanup-helper-close-failed','cleanup-child-unresolved','cleanup-process-visibility-or-liveness-refused',
                'cleanup-original-file-verification-refused','cleanup-directory-inventory-refused',
                'cleanup-original-recheck-or-removal-refused','cleanup-directory-removal-refused','cleanup-deadline-exceeded')) {
                $cleanupCategory
            } else { 'cleanup-unclassified' }
            $cleanupErrors += 'Approved connection cleanup did not complete'
        } finally { $cleanup.finishedUtc = [DateTime]::UtcNow.ToString('o') }
    }
    if ($cleanupErrors.Count) { $failure = (@($failure) + $cleanupErrors | Where-Object { $_ }) -join '; ' }
    if (!$failure) {
        try {
            if ($Mode -eq 'Full') {
                foreach ($control in $context.controls) {
                    $null = Read-LivePublicControlReceipt $paths.testing $control.evidenceId $control.requestOrdinal
                }
                Confirm-LiveWorkerInterruption $context
            } else { Confirm-LiveNormalWorkerShutdown $context }
        } catch {
            $failure = if ($_.Exception.Message -cmatch '^(Worker |Observed worker |Control evidence )') { $_.Exception.Message }
                else { 'Worker lifecycle was not bound to observed worker processes' }
        }
    }
    if ($context.rejoin) {
        try { $variantCollection = Write-LiveRejoinCollection $context (!$failure) }
        catch { $failure = (@($failure, 'Variant collection could not be finalized') | Where-Object { $_ }) -join '; ' }
    }
    if ($modeIsH11 -and !$failure) {
        try { $context.H11ClosedSources=Get-LiveH11ClosedSourceInventory $context }
        catch { $failure='Original H11 role closure or retained source inventory unavailable' }
    }
    $roleIdentities = [ordered]@{}
    foreach ($child in $context.children) {
        $roleIdentities[$child.record.role] = $child.record.identity
    }
    $roleIdentities.Worker = @($context.workers | ForEach-Object { $_.record.identity })
    $manifest = [ordered]@{
        hookEvents=$context.hookEvents.ToArray()
        launchFailure=$context.launchAttempt
        imageVerification=$context.imageVerification
        roleIdentities=$roleIdentities
        schemaVersion=1; subject=$subject; mode=$Mode; runId=$runId; sessionId=$identity
        scope=switch ($Mode) {
            Full { 'windows-live' }
            H11 { 'windows-live-h11' }
            EarlyMovement { 'windows-live-early-movement' }
            RejoinVariant { 'windows-live-rejoin-variant' }
            Protocol { 'windows-live-protocol' }
            OfflineLocal { 'windows-live-offline-local' }
            LaneLimit { 'windows-live-lane-limit' }
            GameplayZero { 'windows-live-gameplay-trial' }
            GameplayImpaired { 'windows-live-gameplay-trial' }
        }
        variant=if ($modeIsVariant) { $Variant }
        variantRegistrySha256=if ($modeIsVariant) { $VariantRegistrySha256 }
        variantCollection=if ($variantCollection) { 'rejoin-collection.json' }
        variantCollectionSha256=$variantCollection.Sha256
        earlyMovement=$context.earlyMovement
        offlineLocal=$context.offlineLocal
        laneLimit=if ($modeIsLaneLimit) {
            @{plannerSha256=$pins.LaneLimitPlannerSha256; adapterSha256=$pins.LaneLimitAdapterSha256}
        }
        protocol=$context.protocol
        artifacts=$pins.ArtifactSha256; stageManifestSha256=$manifestDigest; stageManifest='stage/stage.json'; protocolSha256=$pins.ProtocolSha256
        reviewedStageManifestSha256=$pins.StageManifestSha256; sourceSha256=$pins.SourceSha256; pinsSha256=$pinsDigest
        materializedPlanSha256=$planDigest; materializedPlan=if ($planDigest) { 'materialized-plan.json' }
        tickHz=60; scenarioSha256=$scenarioDigest; anchorSourceTick=$anchorSource; anchorLeadTicks=$anchorLeadTicks; anchorTick=$anchorTick
        processes=@($context.children | ForEach-Object { $_.record })
        workers=@($context.workers | ForEach-Object { $_.record }); phases=$context.phases.ToArray(); controls=$context.controls.ToArray()
        workerInterruption=$context.workerInterruption
        observer='pending independent normalization and comparison'
    }
    if ($modeIsH11) {
        $manifest.h11=@{Selection=$context.H11StartupData.Selection;ClaimsOnly=$true;
            Collection=$context.H11Collection;ClosedSources=$context.H11ClosedSources;
            LifetimeReview=$null;SharedScopeReview=$null;Acceptance='pending independent four-source evidence review'}
    }
    if ($context.D29StartupBinding) { $manifest.d29StartupBinding=$context.D29StartupBinding }
    if ($context.ContactDenialStartupData) {
        $manifest.contactDenialSetup = @{
            claimsOnly=$true; selection=$context.ContactDenialStartupData.Selection
            allocations=$context.ContactDenialStartupData.Associations.ToArray()
            innerObservation=(Get-LiveContactDenialInnerObservation $context)
            retainedOriginalPrefixes=(Get-LiveContactOriginalRetainedPublic $context)
            originalScriptLoad=$context.ContactDenialOriginalScriptLoad
            lifetimeReview=$null; sharedScopeReview=$null
        }
    }
    if ($modeIsVariant -and $context.rejoin) { $manifest.rejoinTiming = $context.rejoin.Timing }
    if ($fullControlTiming) {
        $manifest.fullControlTiming = @{
            schemaVersion=1; ticksPerSecond=[Diagnostics.Stopwatch]::Frequency
            droppedRows=$fullControlTiming.dropped; rows=$fullControlTiming.rows.ToArray()
            failureCategory=(Get-LiveControlFailureCategory $context.hookContext)
        }
    }
    if ($context.FullDisplayApplication) { $manifest.fullDisplayApplication = $context.FullDisplayApplication }
    if ($context.trialHandoffEvidence) {
        $facts = $context.trialHandoffEvidence
        $roles = @($context.children | ForEach-Object { $_.record })
        $facts.TerminalComplete = !$failure -and !$context.active.Count -and
            ($roles.role -join '|') -ceq 'Host|A|B' -and
            @($roles | Where-Object { $_.stop -cne 'Clean' -or $_.exit -isnot [int] -or $_.exit -ne 0 -or !$_.exitedAt }).Count -eq 0 -and
            $facts.Baselines.A -and $facts.Baselines.B -and
            $facts.observedFinish.kind -ceq 'gameplayTrialEnd' -and $facts.observedFinish.AuthorityClosed -eq $true
        if (!$failure -and !$facts.TerminalComplete) {
            $failure = 'Selected trial lacks complete real terminal evidence'
            $manifest.failure = $failure
        }
        $manifest.trialHandoff = $facts
    }
    # Publish both records only after composing all terminal metadata.
    $receipt.launchFailure = $manifest.launchFailure
    $receipt.mode = $Mode
    $receipt.evidenceLayer = switch ($Mode) {
        Full { 'launcher-collection' }
        H11 { 'h11-original-collection' }
        EarlyMovement { 'early-movement-diagnostic' }
        RejoinVariant { 'rejoin-variant-collection' }
        Protocol { 'protocol-diagnostic' }
        OfflineLocal { 'offline-local-collection' }
        LaneLimit { 'lane-limit-collection' }
        GameplayZero { 'gameplay-trial-launcher-collection' }
        GameplayImpaired { 'gameplay-trial-launcher-collection' }
    }
    $receipt.liveAcceptance = if ($usesEarlyPrefix) { 'partial' } else { 'pending independent comparison' }
    $receipt.coverage = if ($modeIsH11) { 'dedicated original H11 collection only; pending independent four-source review' } elseif ($modeIsEarly) { 'partial: A movement and B first baseline only' } elseif ($modeIsProtocol) {
        'partial: protocol diagnostic'
    } elseif ($modeIsOfflineLocal) { 'offline-local-same-rules collection only' }
    elseif ($modeIsLaneLimit) { 'lane-limit boundary collection only' }
    elseif ($modeIsVariant) { $Variant }
    elseif ($trialSelection) { 'selected gameplay trial launcher collection' } else { 'full scenario collection' }
    $receipt.variantCollection = $manifest.variantCollection
    $receipt.variantCollectionSha256 = $manifest.variantCollectionSha256
    $receipt.variantRegistrySha256 = $manifest.variantRegistrySha256
    $receipt.sessionId = $identity
    $receipt.materializedPlan = $manifest.materializedPlan
    $receipt.materializedPlanSha256 = $planDigest
    if ($manifest.trialHandoff) { $receipt.trialHandoff = $manifest.trialHandoff }
    $failure = Publish-LiveSessionResult $paths $manifest $receipt $failure
}
if ($failure) { throw $failure }
Get-Item -LiteralPath (Join-Path $paths.validation 'launcher.json')



