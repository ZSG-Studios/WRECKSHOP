#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup','doctor','list','build','build-client','build-server','build-incompatible-client','build-trial-client','build-trial-server','build-trial-incompatible-client','play-client','play-server','role-graph','live-normalize','live-rejoin-review','test','test-server','addons','check','check-addon','website','layout','consumers','consumers-built','target','abi','world','startup','stale')]
    [string] $Command = 'list',
    [Parameter(Position = 1)]
    [string] $Addon,
    [string[]] $Language,
    [switch] $Offline,
    [switch] $Rebuild,
    [switch] $Steam,
    [ValidateRange(1,2147483647)]
    [int] $KeepRuns = 5,
    [ValidateLength(1,40)]
    [ValidatePattern('(?-i:\A[a-z0-9]+(?:-[a-z0-9]+)*\z)')]
    [string] $RunLabel,
    [string] $ServerAddress,
    [string] $ConnectionFile,
    [string] $Bind,
    [string] $SessionDir,
    [ValidateNotNullOrWhiteSpace()][string] $ValidationDirectory,
    [ValidateNotNullOrWhiteSpace()][string] $LogDirectory,
    [ValidateNotNullOrWhiteSpace()][string] $InterruptionReceiptFile,
    [ValidateNotNullOrWhiteSpace()][string] $PeerExpiryReceiptFile,
    [ValidateNotNullOrWhiteSpace()][string] $FullDisplayReviewInput,
    [ValidatePattern('(?-i:\A[0-9a-fA-F]{64}\z)')][string] $FullDisplayReviewInputSha256,
    [ValidateNotNullOrWhiteSpace()][string] $ReviewInput,
    [ValidatePattern('(?-i:\A[0-9a-fA-F]{64}\z)')][string] $ReviewInputSha256
)

$ErrorActionPreference = 'Stop'
$roleOptionCount = 0
foreach ($name in 'ServerAddress', 'ConnectionFile', 'Bind', 'SessionDir') {
    if ($PSBoundParameters.ContainsKey($name)) { $roleOptionCount++ }
}
if ($Command -ceq 'live-rejoin-review') {
    if (!$Offline -or $Addon -cnotin 'crash-rejoin-inside-timeout','concurrent-same-player' -or
        !$ReviewInput -or !$ReviewInputSha256 -or
        $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process') -or
        @($PSBoundParameters.Keys | Where-Object {
            $_ -notin 'Command','Addon','Offline','ReviewInput','ReviewInputSha256'
        }).Count) {
        throw 'Use live-rejoin-review <proof-id> -Offline -ReviewInput <file> -ReviewInputSha256 <sha256> in the primary workspace.'
    }
    $inputPath = (Resolve-Path -LiteralPath $ReviewInput).ProviderPath
    $bytes = [IO.File]::ReadAllBytes($inputPath)
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $ReviewInputSha256.ToUpperInvariant()) {
        throw 'Closed rejoin review input SHA-256 does not match the reviewer pin.'
    }
    $review = [Text.UTF8Encoding]::new($false, $true).GetString($bytes) | ConvertFrom-Json -AsHashtable
    if ($review -isnot [Collections.IDictionary] -or $review.Count -ne 3 -or
        'ProofId' -cnotin $review.Keys -or 'Paths' -cnotin $review.Keys -or 'Reviewed' -cnotin $review.Keys -or
        $review.ProofId -isnot [string] -or $review.ProofId -cne $Addon -or
        $review.Paths -isnot [Collections.IDictionary] -or !$review.Paths.Count -or
        $review.Reviewed -isnot [Collections.IDictionary] -or !$review.Reviewed.Count) {
        throw 'Expected the selected ProofId and explicit nonempty Paths and Reviewed objects.'
    }
    $runId = [DateTime]::UtcNow.ToString('yyyy-MM-dd_HH-mm-ss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $reviewDirectory = Join-Path $PSScriptRoot "../.data/validation/multiplayer/rejoin-review/$Addon/$runId"
    . "$PSScriptRoot/live/scenarios/rejoin-review.ps1"
    Invoke-LiveRejoinReview -ProofId $Addon -Paths $review.Paths -Reviewed $review.Reviewed -ReviewDirectory $reviewDirectory |
        ConvertTo-Json -Depth 32 -WarningAction Stop
    return
}
if ($Command -cne 'live-normalize' -and ($ReviewInput -or $ReviewInputSha256)) { throw 'Review inputs require live-rejoin-review or live-normalize.' }
function Assert-FullDisplayNormalizationRoute(
    [string] $ReviewInput, [string] $ReviewInputSha256,
    [Collections.IDictionary] $Launcher, [Collections.IDictionary] $Receipt, [Collections.IDictionary] $Plan
) {
    if ([bool]$ReviewInput -ne [bool]$ReviewInputSha256) {
        throw 'Supply both the independently reviewed Full display input and its external SHA-256.'
    }
    if (!$ReviewInput) {
        if ($Plan.Contains('FullDisplay') -or $Plan.Contains('D29Exercise') -or $Launcher.Contains('d29StartupBinding')) {
            throw 'Missing independently reviewed closed Full display intake'
        }
        return
    }
    if ($Launcher.mode -cne 'Full' -or $Receipt.mode -cne 'Full' -or !$Plan.Contains('FullDisplay') -or
        $Launcher.Contains('trialHandoff') -or $Receipt.Contains('trialHandoff')) {
        throw 'Full display review input requires an ordinary annotated Full collection.'
    }
}

function ConvertTo-FullDisplayNormalizationReview(
    [byte[]] $ReviewBytes, [string] $ReviewSha256, [byte[]] $PlanBytes, [Collections.IDictionary] $Launcher
) {
    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($ReviewBytes))
    if ($digest -cne $ReviewSha256.ToUpperInvariant()) { throw 'Full display review input SHA-256 differs from the independent pin.' }
    $envelope = [Text.UTF8Encoding]::new($false, $true).GetString($ReviewBytes) | ConvertFrom-Json -AsHashtable
    if ($envelope -isnot [Collections.IDictionary] -or $envelope.Count -ne 2 -or
        'Plan' -cnotin $envelope.Keys -or 'Application' -cnotin $envelope.Keys) {
        throw 'Expected independently reviewed Full Plan and Application components.'
    }
    $application = $envelope.Application
    $applicationKeys = 'Request','RequestSha256','ScenarioSha256','AuthorityHeader','Event'
    if ($application -isnot [Collections.IDictionary] -or $application.Count -ne $applicationKeys.Count -or
        @($applicationKeys | Where-Object { $_ -cnotin $application.Keys }).Count -or
        $application.Request -isnot [Collections.IDictionary] -or !$application.Request.Count -or
        $application.AuthorityHeader -isnot [Collections.IDictionary] -or !$application.AuthorityHeader.Count -or
        $application.Event -isnot [Collections.IDictionary] -or !$application.Event.Count -or
        $application.RequestSha256 -isnot [string] -or $application.RequestSha256 -cnotmatch '\A[0-9a-fA-F]{64}\z' -or
        $application.ScenarioSha256 -isnot [string] -or $application.ScenarioSha256 -cnotmatch '\A[0-9a-fA-F]{64}\z') {
        throw 'Missing independently reviewed Full Application request, digests, original authority header or event.'
    }
    $reviewInput = $envelope.Plan
    $plan = [Text.UTF8Encoding]::new($false, $true).GetString($PlanBytes) | ConvertFrom-Json -AsHashtable
    if ($plan -isnot [Collections.IDictionary]) { throw 'Expected a materialized Full display plan.' }
    $requiredKeys = 'PlanSha256','OriginalPlan','Expected','AnchorSourceTick','AnchorLeadTicks'
    $split = $plan.Contains('D29Exercise')
    if ($split) { $requiredKeys += 'ControlExercise' }
    if ($reviewInput -isnot [Collections.IDictionary] -or $reviewInput.Count -ne $requiredKeys.Count -or
        @($requiredKeys | Where-Object { $_ -cnotin $reviewInput.Keys }).Count -or
        $reviewInput.PlanSha256 -isnot [string] -or $reviewInput.PlanSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $reviewInput.OriginalPlan -isnot [hashtable] -or $reviewInput.OriginalPlan.ContainsKey('FullDisplay') -or
        $reviewInput.Expected -isnot [hashtable] -or $reviewInput.Expected.Scope -cne 'windows-live') {
        throw 'Expected independently reviewed Full plan and checkpoint inputs.'
    }
    if ($split) {
        if ($plan.D29Exercise -isnot [string] -or $plan.D29Exercise -cne 'FullDisplay' -or
            $reviewInput.ControlExercise -isnot [string] -or $reviewInput.ControlExercise -cne 'FullDisplay' -or
            $reviewInput.OriginalPlan.ContainsKey('D29Exercise')) {
            throw 'Expected an independently reviewed FullDisplay exercise and its unsplit original plan.'
        }
        # These launcher bindings tie the reviewed input to the original startup and closure.
        # The trace reader still verifies the independent application against the actual journal.
        $startup = $Launcher.d29StartupBinding
        $closed = $Launcher.fullDisplayApplication
        $hostRecords = @($Launcher.processes | Where-Object role -CEQ 'Host')
        if ($startup -isnot [Collections.IDictionary] -or
            $startup.Case -isnot [string] -or $startup.Case -cne 'FullDisplay' -or
            $startup.NativeCaseExpected -isnot [string] -or $startup.NativeCaseExpected -cne 'D29Display' -or
            $startup.ClaimsOnly -isnot [bool] -or !$startup.ClaimsOnly -or
            $startup.Run -isnot [long] -or $startup.Session -isnot [long] -or
            $startup.HostProcess -isnot [long] -or $startup.HostProcess -le 0 -or
            $startup.Run -ne $Launcher.sessionId -or $startup.Session -ne $Launcher.sessionId -or
            $hostRecords.Count -ne 1 -or $startup.HostProcess -ne $hostRecords[0].identity -or
            $closed -isnot [Collections.IDictionary] -or $closed.Count -ne $applicationKeys.Count -or
            @($applicationKeys | Where-Object { $_ -cnotin $closed.Keys }).Count -or
            $closed.ScenarioSha256 -isnot [string] -or $closed.RequestSha256 -isnot [string] -or
            $startup.ScenarioSha256 -isnot [string] -or
            $closed.ScenarioSha256 -ine $application.ScenarioSha256 -or
            $startup.ScenarioSha256 -ine $application.ScenarioSha256 -or
            $closed.RequestSha256 -ine $application.RequestSha256) {
            throw 'FullDisplay review does not match the original startup and closed application.'
        }
    } elseif ($Launcher.Contains('d29StartupBinding') -or $reviewInput.OriginalPlan.ContainsKey('D29Exercise')) {
        throw 'Legacy Full display review cannot carry a split exercise binding.'
    }
    if ($reviewInput.OriginalPlan.AnchorTick -isnot [long] -or $reviewInput.AnchorSourceTick -isnot [long] -or
        $reviewInput.AnchorLeadTicks -isnot [long] -or $reviewInput.OriginalPlan.AnchorTick -ne $Launcher.anchorTick -or
        $reviewInput.AnchorSourceTick -ne $Launcher.anchorSourceTick -or $reviewInput.AnchorLeadTicks -ne $Launcher.anchorLeadTicks) {
        throw 'Closed launcher anchor differs from the independent Full review.'
    }
    if ($reviewInput.PlanSha256 -cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($PlanBytes))) {
        throw 'Materialized Full plan bytes differ from the independent plan pin.'
    }
    $fullDisplayReview = @{
        PlanBytes = $PlanBytes; PlanSha256 = $reviewInput.PlanSha256; OriginalPlan = $reviewInput.OriginalPlan
        Application = $application
    }
    if ($split) { $fullDisplayReview.ControlExercise = $reviewInput.ControlExercise }
    @{
        Expected = $reviewInput.Expected
        FullDisplayReview = $fullDisplayReview
    }
}

if ($Command -ne 'live-normalize' -and ($FullDisplayReviewInput -or $FullDisplayReviewInputSha256)) {
    throw 'Full display review inputs require live-normalize.'
}
if ($Command -eq 'live-normalize') {
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')) {
        throw 'live-normalize requires the primary workspace.'
    }
    if (!$ValidationDirectory -or !$LogDirectory -or
        @($PSBoundParameters.Keys | Where-Object {
            $_ -notin 'Command','ValidationDirectory','LogDirectory','InterruptionReceiptFile','PeerExpiryReceiptFile','FullDisplayReviewInput','FullDisplayReviewInputSha256','ReviewInput','ReviewInputSha256'
        }).Count) {
        throw 'Use live-normalize -ValidationDirectory <directory> -LogDirectory <directory> with optional independent receipt files.'
    }
    $validationInputs = @{
        Launcher = Join-Path $ValidationDirectory 'launcher.json'
        Receipt = Join-Path $ValidationDirectory 'result.json'
        Plan = Join-Path $ValidationDirectory 'materialized-plan.json'
    }
    $traceInputs = @{
        Expected = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/tests/multiplayer/expected.psd1"
        LogDirectory = $LogDirectory
    }
    foreach ($name in 'Launcher','Receipt') {
        $traceInputs[$name] = Get-Content -LiteralPath $validationInputs[$name] -Raw | ConvertFrom-Json -AsHashtable
    }
    if ($FullDisplayReviewInput -or $ReviewInput) {
        $planFile = (Resolve-Path -LiteralPath $validationInputs.Plan).ProviderPath
        $planBytes = [IO.File]::ReadAllBytes($planFile)
        $traceInputs.Plan = [Text.UTF8Encoding]::new($false, $true).GetString($planBytes) | ConvertFrom-Json -AsHashtable
        $planDigest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($planBytes))
    } else {
        $traceInputs.Plan = Get-Content -LiteralPath $validationInputs.Plan -Raw | ConvertFrom-Json -AsHashtable
        $planDigest = (Get-FileHash -LiteralPath $validationInputs.Plan).Hash
    }
    if ($traceInputs.Receipt.launcherSha256 -cne (Get-FileHash -LiteralPath $validationInputs.Launcher).Hash -or
        $traceInputs.Launcher.materializedPlanSha256 -cne $planDigest -or
        $traceInputs.Receipt.materializedPlanSha256 -cne $traceInputs.Launcher.materializedPlanSha256) {
        throw 'Launcher and materialized plan must match the completed collection receipt.'
    }
    if ($ReviewInput -or $ReviewInputSha256) {
        if (!$ReviewInput -or !$ReviewInputSha256 -or $FullDisplayReviewInput -or $FullDisplayReviewInputSha256 -or
            $InterruptionReceiptFile -or $PeerExpiryReceiptFile -or $traceInputs.Plan.D29Exercise -cne 'AddonDenial') {
            throw 'Independent AddonDenial review requires its original selected intake only.'
        }
        $reviewBytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $ReviewInput).ProviderPath)
        if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($reviewBytes)) -cne $ReviewInputSha256.ToUpperInvariant()) {
            throw 'AddonDenial review bytes differ from the independent pin.'
        }
        $review = [Text.UTF8Encoding]::new($false, $true).GetString($reviewBytes) | ConvertFrom-Json -AsHashtable
        . "$PSScriptRoot/live/trace.ps1"
        . "$PSScriptRoot/live/session/viewer-display.ps1"
        . "$PSScriptRoot/live/session/full-display-review.ps1"
        Confirm-LiveAddonDenialEvidence $traceInputs.Launcher $traceInputs.Receipt $traceInputs.Plan $planDigest $review $LogDirectory |
            ConvertTo-Json -Depth 32 -WarningAction Stop
        return
    }
    Assert-FullDisplayNormalizationRoute $FullDisplayReviewInput $FullDisplayReviewInputSha256 $traceInputs.Launcher $traceInputs.Receipt $traceInputs.Plan
    if ($FullDisplayReviewInput) {
        $reviewFile = (Resolve-Path -LiteralPath $FullDisplayReviewInput).ProviderPath
        $prepared = ConvertTo-FullDisplayNormalizationReview ([IO.File]::ReadAllBytes($reviewFile)) $FullDisplayReviewInputSha256 $planBytes $traceInputs.Launcher
        $traceInputs.Expected = $prepared.Expected
        $traceInputs.FullDisplayReview = $prepared.FullDisplayReview
    }
    if ($InterruptionReceiptFile) {
        $traceInputs.InterruptionReceipt = Get-Content -LiteralPath $InterruptionReceiptFile -Raw | ConvertFrom-Json -AsHashtable
    }
    if ($PeerExpiryReceiptFile) {
        $traceInputs.PeerExpiryReceipt = Get-Content -LiteralPath $PeerExpiryReceiptFile -Raw | ConvertFrom-Json -AsHashtable
    }
    . "$PSScriptRoot/live/trace.ps1"
    ConvertFrom-LiveTrace @traceInputs | ConvertTo-Json -Depth 32 -WarningAction Stop
    return
}
if ($ValidationDirectory -or $LogDirectory -or $InterruptionReceiptFile -or $PeerExpiryReceiptFile) {
    throw 'Live trace inputs require live-normalize.'
}
function Invoke-GameplayTrialRoleBuild(
    [ValidateSet('client','server','incompatible-client')][string] $Role,
    [switch] $Offline
) {
    $ordinary = Get-LiveRolePaths
    $trialRoot = Join-Path $ordinary.BuildRoot 'live/gameplay-trial'
    $target = Join-Path $trialRoot "targets/$Role"
    $features = switch ($Role) {
        client { 'client,gameplay-trial' }
        server { 'server,gameplay-trial' }
        'incompatible-client' { 'test-incompatible-client,gameplay-trial' }
    }
    $destination = switch ($Role) {
        client { Join-Path $trialRoot 'client/wreckshop.exe' }
        server { Join-Path $trialRoot 'server/wreckshop.exe' }
        'incompatible-client' { Join-Path $trialRoot 'client/wreckshop-client-incompatible.exe' }
    }
    $flags = @('build', '--locked', '--profile', 'dev', '-p', 'wreckshop', '--bin', 'wreckshop',
        '--no-default-features', '--features', $features, '--target-dir', $target)
    if ($Offline) { $flags += '--offline' }

    Invoke-InWorkspace {
        Assert-LiveRoleTarget
        if ($Role -eq 'server' -and !(Test-Path -LiteralPath $ordinary.ServerWorker -PathType Leaf)) {
            throw 'Build the ordinary server and verify its compatible published worker before the trial build.'
        }
        $previousBuildDir = [Environment]::GetEnvironmentVariable('CARGO_BUILD_BUILD_DIR', 'Process')
        try {
            $env:CARGO_BUILD_BUILD_DIR = $ordinary.BuildRoot
            Invoke-Cargo "$rust/bin/cargo.exe" $flags
            if ($LASTEXITCODE) { throw "Gameplay trial $Role build exited $LASTEXITCODE." }
        } finally {
            [Environment]::SetEnvironmentVariable('CARGO_BUILD_BUILD_DIR', ($previousBuildDir ?? [NullString]::Value), 'Process')
        }
        $program = Join-Path $target 'debug/wreckshop.exe'
        if ($Role -eq 'server') {
            if (!(Test-Path -LiteralPath $program -PathType Leaf)) { throw "Cargo did not produce $program." }
            $worker = Join-Path $trialRoot 'server/wreckshop-worker.exe'
            Publish-LiveProgram $ordinary.ServerWorker $worker
            Get-FileHash -LiteralPath $worker
        }
        Publish-LiveProgram $program $destination
        Get-FileHash -LiteralPath $destination
    }
}

if ($Command -in 'build-client','build-server','build-incompatible-client','build-trial-client','build-trial-server','build-trial-incompatible-client','play-client','play-server','role-graph') {
    if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')) {
        throw 'Live role commands require the primary workspace build.'
    }
    if ($Language -or $Rebuild -or $Steam -or $PSBoundParameters.ContainsKey('KeepRuns') -or
        $PSBoundParameters.ContainsKey('RunLabel')) {
        throw "Unsupported option for $Command."
    }
    $role = if ($Command -like '*-client') { 'client' } else { 'server' }
    $buildingRole = $Command -like 'build-*'
    if ($buildingRole -or $Command -eq 'role-graph') {
        if ($PSBoundParameters.ContainsKey('Addon') -or $roleOptionCount) {
            throw "$Command accepts only -Offline."
        }
    } elseif ($Offline -or [string]::IsNullOrWhiteSpace($Addon) -or $roleOptionCount -ne 2 -or
        ($role -eq 'client' -and ([string]::IsNullOrWhiteSpace($ServerAddress) -or [string]::IsNullOrWhiteSpace($ConnectionFile))) -or
        ($role -eq 'server' -and ([string]::IsNullOrWhiteSpace($Bind) -or [string]::IsNullOrWhiteSpace($SessionDir)))) {
        throw 'Use play-client <experience> -ServerAddress <address> -ConnectionFile <file> or play-server <experience> -Bind <address> -SessionDir <directory>.'
    }
    . "$PSScriptRoot/workspace.ps1"
    Assert-ValidationMain
    . "$PSScriptRoot/windows/toolchain.ps1"
    . "$PSScriptRoot/live/roles.ps1"
    if ($Command -in 'build-trial-client','build-trial-server','build-trial-incompatible-client') {
        $trialRole = $Command.ToLowerInvariant().Substring('build-trial-'.Length)
        Invoke-GameplayTrialRoleBuild -Role $trialRole -Offline:$Offline
        return
    }
    if ($Command -eq 'build-incompatible-client') {
        Invoke-IncompatibleLiveClientBuild
        return
    }
    if ($Command -eq 'role-graph') {
        . "$PSScriptRoot/live/graph.ps1"
        Invoke-InWorkspace { Assert-LiveRoleTarget }
        $serverGraph = @(Get-LiveRoleCargoTree -Role server -Target $pin.Target -Offline:$Offline)
        $clientGraph = @(Get-LiveRoleCargoTree -Role client -Target $pin.Target -Offline:$Offline)
        $result = Assert-LiveRoleGraphs $root $serverGraph $clientGraph
        $rolePaths = Get-LiveRolePaths
        [ordered]@{
            target = $pin.Target
            expectedImages = [ordered]@{ client = $rolePaths.Client; server = $rolePaths.Server }
            server = $serverGraph
            client = $clientGraph
            clientControl = $result.ClientControl
            typeOnly = $result.TypeOnly
        } | ConvertTo-Json -Depth 4
        return
    }
    if ($buildingRole) {
        Invoke-LiveRoleBuild $role -Offline:$Offline
        return
    }
    if ($role -eq 'client') { Invoke-LiveRolePlay $role $Addon $ServerAddress $ConnectionFile }
    else { Invoke-LiveRolePlay $role $Addon $Bind $SessionDir }
    exit $LASTEXITCODE
}
if ($roleOptionCount) { throw 'Live play options require play-client or play-server.' }

if ($Command -in 'setup','doctor','list' -and
    ($PSBoundParameters.ContainsKey('KeepRuns') -or $PSBoundParameters.ContainsKey('RunLabel'))) {
    throw '-KeepRuns and -RunLabel apply to build, test, addons, check, check-addon, website, layout, consumers, consumers-built, target, abi, world or startup.'
}
$launcherInvocation = @('tools/wreckshop.ps1', $Command)
if ($Steam) {
    if ($Command -notin 'build','test') { throw '-Steam applies to build or test.' }
    $launcherInvocation += '-Steam'
}
if ($Addon) { $launcherInvocation += $Addon }
if ($Language) { $launcherInvocation += @('-Language') + $Language }
if ($Offline) { $launcherInvocation += '-Offline' }
if ($Rebuild) { $launcherInvocation += '-Rebuild' }
if ($PSBoundParameters.ContainsKey('KeepRuns')) { $launcherInvocation += @('-KeepRuns', "$KeepRuns") }
if ($RunLabel) { $launcherInvocation += @('-RunLabel', $RunLabel) }
. "$PSScriptRoot/discovery.ps1"
$inventory = Get-Inventory
$addonPackages = @($inventory.Packages | Where-Object State -eq 'current')
$serverCases = @()
$focusedServer = $false
if ($Command -eq 'test-server') {
    if (!$IsWindows -or $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process') -or
        !$Offline -or $Language -or $Rebuild) {
        throw 'Use test-server with -Offline on the primary Windows workspace.'
    }
    $serverGroups = [ordered]@{
        timing = @{
            Parts = [ordered]@{
                ServerSessionUnitTests = 'server::sessions::stop::tests::'
                ServerSimulationUnitTests = 'server::simulation::step_control::'
                WindowsServerFirstFenceTimingUnitTests = 'server::live::timing::tests::'
                WindowsServerFirstFenceSolveProbeUnitTests = 'server::simulation::solve_probe::tests::'
            }
            Expected = 13
            Sha256 = '16EB9009022843D3BD36BCC37B899477DE3F37A7BF6F2DE610E39A5F2E24E81C'
        }
        presentation = @{
            Parts = [ordered]@{
                ServerSessionPresentationUnitTests = 'server::sessions::presentation::tests::'
                ServerAuthorityPresentationUnitTests = 'server::authority::presentation::tests::'
                ServerLivePresentationUnitTests = 'server::live::observations::'
                WindowsContactDenialStartupUnitTests = 'runtime::launch::contact_denial_startup::tests::'
                SharedPeerWireUnitTests = 'shared::diagnostics::wire::peer_wire_tests::'
                WindowsSharedScriptLoadWireUnitTests = 'shared::diagnostics::wire::script_load_wire_tests::'
            }
            Expected = 26
            Sha256 = '354DD386954B83DA995866202400EE5596A1CE30292429D00DDA90460F8E0567'
        }
        'protocol-diagnostics' = @{
            Parts = @{ ServerProtocolDiagnosticUnitTests = 'server::authority::protocol_diagnostics::tests::' }
            Expected = 5
            Sha256 = '97BB69D9409F67600EF2CD6E8F189C1553D15455F06D5DEB4AC2698330FF42E8'
        }
        'control-files' = @{
            Parts = @{ ServerControlFileUnitTests = 'server::authority::control_files::tests::' }
            Expected = 5
            Sha256 = '24DEB840557CF0CBF620233EF7257C7530C92E6BC6C995E761F0D16F32026E23'
        }
        lifecycle = @{
            Parts = @{ WindowsServerControlFileLifecycleUnitTests = 'server::authority::control_files::lifecycle_tests::' }
            Expected = 4
            Sha256 = '7ACA9D8CC6828BE0E617CEC40F4B67E276F2AE7143A5E00465C0D6C24D74FB35'
        }
        'restoration-job' = @{
            Parts = @{ WindowsServerRestorationJobUnitTests = 'server::authority::controls::construction::tests::' }
            Expected = 6
            Sha256 = 'F80F2B8506FEC632EDA1E52F281AE1E31693DBDFC38E10680F097A396A61AA60'
        }
        'restoration-stop' = @{
            Parts = @{ WindowsServerRestorationStopUnitTests = 'server::live::shutdown_tests::' }
            Expected = 1
            Sha256 = '830CF555B1C3F947496825EA87BBC235C41291A8F8895CA8258F4451E1FF44F9'
        }
        'restoration-adapter' = @{
            Parts = @{ WindowsServerRestorationAdapterUnitTests = 'server::authority::controls::restoration::tests::' }
            Expected = 6
            Sha256 = '3A2B6579A023ED0446831E8A3EE00BAE6EA18D9D9BD391C261B5656CA2F8332D'
        }
        'adapter-timing' = @{
            Parts = @{ WindowsServerAdapterTimingUnitTests = 'server::authority::controls::adapter_timing_tests::' }
            Expected = 6
            Sha256 = 'A059B91DC01C79871E550083E577EC9BADE2F8C9A84DE2B8171F62F5E8989720'
        }
        'peer-timing' = @{
            Parts = @{ WindowsServerPeerTimingUnitTests = 'server::authority::peer_timing::tests::' }
            Expected = 12
            Sha256 = '36E7843184FA01326C3F483C95F71254A0D87921BD9B6BF3EBC3CAE935AA77E1'
        }
        'native-timing' = @{
            Parts = @{ WindowsServerNativeTimingUnitTests = 'server::authority::peer_timing::native_tests::' }
            Expected = 8
            Sha256 = '913880694E228840224994A937772EF025E5667703B8980A9D44162526219484'
        }
        'applied-input' = @{
            Parts = @{ ServerAuthorityUnitTests = 'server::authority::tests::' }
            Expected = 31
            Sha256 = 'DC8A577A087C855B062C9F6F4481E42222C0989159B871688B0F820C384CA15B'
        }
    }
    # One locked Cargo invocation for a reviewed set of named selectors.
    $focusedServer = $Addon -cmatch '\Afocused\+'
    $requestedGroups = if ($focusedServer) { $Addon.Substring(8).Split('+') } else { $Addon }
    $selection = [ordered]@{}
    foreach ($name in @($requestedGroups)) {
        if (!$name -or $name -cnotin $serverGroups.Keys -or $selection.Contains($name)) {
            throw 'Use test-server <selector> or test-server focused+<selector>[+<selector>...] with distinct registered names and -Offline.'
        }
        if ($focusedServer -and $name -ceq 'applied-input') {
            throw 'Use test-server applied-input separately with -Offline.'
        }
        $selection[$name] = $null
    }
    if (!$selection.Count) { throw 'A server selector is required.' }
    if (!$focusedServer -and @($inventory.Subjects | Where-Object {
        $_.Id -ceq "workspace/test-server/$Addon" -and $_.State -ceq 'current'
    }).Count -ne 1) { throw 'The selected server receipt subject is not registered exactly once.' }
    if ($focusedServer -and @($inventory.Subjects | Where-Object {
        $_.Id -ceq 'workspace/test-server/focused' -and $_.State -ceq 'current'
    }).Count -ne 1) { throw 'The focused server receipt subject is not registered exactly once.' }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($groupName in $serverGroups.Keys) {
        $group = $serverGroups[$groupName]
        $present = @($group.Parts.Keys | Where-Object { $inventory.ContainsKey($_) })
        if (!$present.Count -and !$selection.Contains($groupName)) { continue }
        $cases = @(foreach ($key in $group.Parts.Keys) {
            $pattern = '\A' + [regex]::Escape($group.Parts[$key]) + '[A-Za-z0-9_]+\z'
            foreach ($name in $inventory[$key]) {
                if ($name -isnot [string] -or $name -cnotmatch $pattern -or !$seen.Add($name)) {
                    throw "The registered test-server $groupName inventory has a wrong-scope or repeated case."
                }
                $name
            }
        })
        if ($cases.Count -ne $group.Expected -or (Get-TextHash ($cases -join [char]10)) -cne $group.Sha256) {
            throw "The registered test-server $groupName inventory differs from the reviewed case names."
        }
        if ($selection.Contains($groupName)) { $selection[$groupName] = $cases }
    }
    $serverCases = @(foreach ($name in $selection.Keys) {
        if (!$selection[$name]) { throw "No test-server cases selected for $name." }
        $selection[$name]
    })
} elseif ($Command -eq 'check-addon') {
    if ($Language -or !$Addon) { throw 'Use check-addon <addon-id> without -Language.' }
    $addonPackages = @($addonPackages | Where-Object Id -ceq $Addon)
    if ($addonPackages.Count -ne 1) { throw "unknown addon $Addon" }
    $Language = $addonPackages[0].Language
    $Command = 'check'
} elseif ($Command -eq 'startup') {
    $experience = @($inventory.Experiences | Where-Object { $_.Id -ceq $Addon -and $_.State -eq 'current' -and $_.Suite -ceq 'startup' })
    if ($experience.Count -ne 1) { throw "Use startup <experience-id>. No startup suite for '$Addon'." }
} elseif ($Addon) { throw 'A package ID applies only to check-addon or startup.' }
if ($Command -eq 'stale' -and ($Language -or $Offline -or $Rebuild -or $Steam)) { throw 'stale takes no options.' }
if ($Language -and $Command -notin 'list','addons','check') { throw '-Language applies to list, addons or check.' }
if ($Rebuild -and $Command -notin 'addons','check') { throw '-Rebuild applies to addons or check.' }
if ($Command -eq 'setup') {
    & "$PSScriptRoot/windows/setup.ps1" -Offline:$Offline
    return
}
. "$PSScriptRoot/workspace.ps1"
. "$PSScriptRoot/windows/toolchain.ps1"
$targets = (Import-PowerShellDataFile "$PSScriptRoot/addons/catalog.psd1").Targets
if ($Language) {
    $selected = @{}
    foreach ($requested in ($Language -split ',' | ForEach-Object { $_.Trim() } | Select-Object -Unique)) {
        $match = $targets | Where-Object {
            if ($Addon) { $requested -eq $_.Id } else { $requested -in $_.Id,$_.Name,$_.Alias }
        }
        if (!$match) { throw "Unknown language '$requested'. Run tools/wreckshop.ps1 list." }
        $selected[$match.Id] = $true
    }
    $targets = @($targets | Where-Object { $selected.ContainsKey($_.Id) })
}
if ($Command -eq 'list') {
    $targets | ForEach-Object { [pscustomobject]$_ } | Select-Object Id,Name,Tool,Profile
    return
}
# Reports which retained results still describe the checkout.
if ($Command -eq 'stale') {
    $subjects = @($inventory.Subjects | Where-Object State -eq 'current' | ForEach-Object Id) + $addonPackages.Path
    foreach ($subject in $subjects) {
        foreach ($run in Get-ChildItem -LiteralPath "$data/validation/$subject" -Directory -ErrorAction SilentlyContinue) {
            $file = "$($run.FullName)/result.json"
            if (!(Test-Path -LiteralPath $file -PathType Leaf)) { Write-Output "$subject/$($run.Name) stale: no receipt"; continue }
            # One broken receipt must not hide the rest.
            try {
                $receipt = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -ErrorAction Stop
                if (!$receipt.result) { throw 'no result' }
                $failure = if ($receipt.result -cne 'pass') { ", receipt result $($receipt.result)" }
                Write-Output "$subject/$($run.Name) $(Get-ReceiptState $root $inventory $receipt)$failure"
            } catch { Write-Output "$subject/$($run.Name) invalid: the receipt cannot be read" }
        }
    }
    return
}
if ($Command -eq 'doctor') {
    Invoke-InWorkspace {
        $findings = @(Get-ToolchainFindings)
        if ($findings) {
            throw "$($findings -join "`n")`nRun setup."
        }
        Invoke-Compiler "$rust/bin/rustc.exe" --version
        Invoke-LoggedCargo '--version'
        Invoke-Compiler "$($paths.wasi)/bin/clang.exe" --version
        Write-Host 'Zig ' -NoNewline
        Invoke-Compiler "$($paths.zig)/zig.exe" version
        Invoke-Compiler "$($paths.odin)/odin.exe" version
        Invoke-Compiler "$($paths.c3)/c3c.exe" --version
        Write-Host '.NET ' -NoNewline
        Invoke-Compiler "$($paths.dotnet)/dotnet.exe" --version
        Write-Host 'Node ' -NoNewline
        Invoke-Compiler "$($paths.node)/node.exe" --version
        Write-Host 'AssemblyScript ' -NoNewline
        Invoke-Compiler "$($paths.node)/node.exe" "$($paths.asc)/bin/asc.js" --version
        Write-Host "Luau $($toolPackages.luau.Directory.Split('/')[1]) compiler and VM sources"
    }
    return
}

function Invoke-CargoRun([string] $Subject, [string[]] $CargoArgs, [string[]] $SelectedCases) {
    $cargoArgs += '--locked'
    if ($Offline) { $cargoArgs += '--offline' }
    if ($SelectedCases) { $cargoArgs += @('--', '--exact', '--test-threads=1') + $SelectedCases }
    $runPaths = Get-RunPaths $Subject
    $receipt = New-RunReceipt $Subject (@('tools/cargo.ps1') + $cargoArgs)
    $receipt.launcherCommand = $launcherInvocation
    if ($focusedServer) {
        $receipt.focused = [ordered]@{
            layer = 'selected Windows server unit tests'
            selectors = @($selection.Keys)
            groups = $selection
            selected = $SelectedCases.Count
            caseSha256 = Get-TextHash ($SelectedCases -join [char]10)
            logLimitBytes = 4194304
            outputExceeded = $false
        }
    }
    $receipt.cargoLockSha256 = (Get-FileHash -LiteralPath "$root/Cargo.lock").Hash
    $receipt.workspaceManifestSha256 = (Get-FileHash -LiteralPath "$root/Cargo.toml").Hash
    $testAssetsPath = $runPaths.testing
    $log = "$($runPaths.logs)/$($cargoArgs[0]).log"
    [void][IO.Directory]::CreateDirectory($runPaths.logs)
    "cargo $($cargoArgs -join ' ')" | Set-Content -LiteralPath $log
    $isWorker = $Subject -eq 'game/runtime/addon-worker/build'
    $receipt.build.role = if ($SelectedCases) { 'Windows server-only test' }
        elseif ($isWorker) { 'addon-worker' }
        elseif ($Steam) { 'host workspace, default and Steam features; no separate server role is built' }
        else { 'host workspace, default features; no separate server role is built' }
    $receipt.required = 'compiler', 'linker', 'artifacts'
    try {
        # Asking a program for its version starts it.
        if ($IsWindows) { Assert-RecordedCompiler }
        $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
        $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
        $receipt.inputPaths = @(if ($isWorker) {
                Get-BuildInputs; 'game/runtime/addon-worker', 'game/runtime/bindings', 'engine/wasmtime'
            } else { Get-WorkspaceInputs })
        if ($focusedServer) { $receipt.inputPaths += 'tools/xmake.ps1', 'xmake.lua' }
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        if ($focusedServer) {
            if ($receipt.inputs['Cargo.lock'] -cne $receipt.cargoLockSha256 -or
                $receipt.inputs['Cargo.toml'] -cne $receipt.workspaceManifestSha256 -or
                $receipt.inputs['tools/windows/rust.psd1'] -cne $sourceIdentity.rustPinSha256 -or
                $receipt.inputs['tools/windows/packages.psd1'] -cne $sourceIdentity.toolPinsSha256) {
                throw 'Selected server input pins changed during preparation.'
            }
            $receipt.focused.preparedAt = [DateTime]::UtcNow.ToString('o')
            $remaining = $receipt.focused.logLimitBytes - (Get-Item -LiteralPath $log).Length
            # Drain even after the cap. A truncated log can never yield a pass.
            & "$PSScriptRoot/cargo.ps1" @cargoArgs 2>&1 | ForEach-Object {
                $line = [string]$_
                $remaining -= [Text.Encoding]::UTF8.GetByteCount($line) + [Environment]::NewLine.Length
                if ($remaining -ge 0) { $line } else { $receipt.focused.outputExceeded = $true }
            } | Add-Content -LiteralPath $log -Encoding utf8
            $receipt.exitCode = $LASTEXITCODE
            $receipt.focused.cargoFinishedAt = [DateTime]::UtcNow.ToString('o')
            $receipt.focused.logSha256 = (Get-FileHash -LiteralPath $log).Hash
        } else {
            & "$PSScriptRoot/cargo.ps1" @cargoArgs 2>&1 | Tee-Object -FilePath $log -Append | Out-Host
            $receipt.exitCode = $LASTEXITCODE
        }
        if ($SelectedCases) { $receipt.cargoExitCode = $receipt.exitCode }
        $receipt.result = if ($receipt.exitCode -eq 0) { 'pass' } else { 'fail' }
        if ($cargoArgs[0] -eq 'test') {
            $lines = @(Get-Content -LiteralPath $log)
            $testInventory = if ($SelectedCases) { @{ UnitTests = @{ wreckshop = $SelectedCases }; IgnoredTests = @() } }
                elseif ($Command -ceq 'test') {
                    $unitTests = $inventory.UnitTests.Clone()
                    if ($IsWindows) {
                        $unitTests.wreckshop = @($unitTests.wreckshop) + @($inventory.WindowsContactDenialStartupUnitTests) +
                            @($inventory.WindowsClientPeerObservationUnitTests) +
                            @($inventory.WindowsClientScriptLoadWitnessUnitTests) + @($inventory.WindowsSharedScriptLoadWireUnitTests)
                    }
                    $unitTests.wreckshop = @($unitTests.wreckshop) + @($inventory.SharedPeerWireUnitTests)
                    @{ UnitTests = $unitTests; IgnoredTests = $inventory.IgnoredTests }
                } else { $inventory }
            $tests = Compare-CargoTests $lines $testInventory -Selected:([bool]$SelectedCases)
            $receipt.counts = $tests.Counts
            $receipt.skipped = $tests.Skipped
            $artifactLines = if ($SelectedCases) { $tests.ArtifactLines } else { $lines }
            $receipt.build.artifacts = Get-TestArtifacts $artifactLines
            Set-CaseResult $receipt $tests.Problems
            if ($SelectedCases -and ($receipt.build.artifacts -isnot [System.Collections.IDictionary] -or
                $receipt.build.artifacts.Count -ne 1 -or $receipt.build.artifacts.Values -cnotmatch '\A[0-9A-F]{64}\z')) {
                Set-CaseResult $receipt 'results: selected server tests require one hashed test binary'
            }
            if ($focusedServer) {
                if ($receipt.focused.outputExceeded) {
                    Set-CaseResult $receipt 'results: selected server test output exceeded the log limit'
                } elseif ($receipt.result -eq 'pass') {
                    $state = Get-ResultState $root $receipt.inputs $receipt.inputPaths
                    if ($state -cne 'current') { Set-CaseResult $receipt "results: selected server inputs are $state" }
                }
            }
            if (!$SelectedCases -and $receipt.result -eq 'pass') { Set-CaseResult $receipt @(Compare-Catalog) }
        } else {
            $receipt.skipped = @(@{ what = 'tests'; reason = "the $($cargoArgs[0]) command does not run tests" })
            $names = if ($isWorker) { 'wreckshop-worker' } else { 'wreckshop', 'wreckshop-worker', 'wreckshop-dotnet-pack' }
            $artifacts = [ordered]@{}
            foreach ($name in $names) { $artifacts[$name] = Get-ArtifactHash "$data/build/debug/$name.exe" }
            $receipt.build.artifacts = $artifacts
        }
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $receipt.exitCode = 1
        $receipt.result = 'fail'
        $receipt.error = $_.Exception.Message
        if ($focusedServer) {
            $receipt.error = $receipt.error.Substring(0, [Math]::Min(512, $receipt.error.Length))
        } else { $receipt.error | Tee-Object -FilePath $log -Append | Out-Host }
    } finally {
        Write-RunReceipt $runPaths $receipt
    }
    return $receipt.result
}

# Hashes of the test binaries Cargo says it ran.
function Get-TestArtifacts([string[]] $Lines) {
    $artifacts = [ordered]@{}
    foreach ($line in $Lines) {
        if ($line -cmatch '^\s*Running .*\((.+-[0-9a-f]{16}(?:\.exe)?)\)\s*$') {
            $path = [IO.Path]::Combine($root, $Matches[1])
            $artifacts[[IO.Path]::GetFileName($path)] = Get-ArtifactHash $path
        }
    }
    if (!$artifacts.Count) { return 'missing: Cargo named no test binary' }
    return $artifacts
}

function Set-CaseResult($Receipt, [string[]] $Problems) {
    if (!$Problems) { return }
    $Receipt.result = 'fail'
    $Receipt.exitCode = 1
    if ($focusedServer) { $Problems = @($Problems | Select-Object -First 4 | ForEach-Object { $_.Substring(0, [Math]::Min(256, $_.Length)) }) }
    $Receipt.error = $Problems -join "`n"
    Write-Host $Receipt.error
}

# The offline catalog must print exactly the frozen lines.
function Compare-Catalog {
    $cargo = @('run', '--quiet', '--locked', '-p', 'wreckshop')
    if ($Steam) { $cargo += '--features', 'steam' }
    if ($Offline) { $cargo += '--offline' }
    # PowerShell drops a bare -- when it calls a script, so it goes in the array.
    $cargo += '--', '--catalog'
    $lines = @(& "$PSScriptRoot/cargo.ps1" @cargo)
    if ($LASTEXITCODE) { return "results: --catalog exited with code $LASTEXITCODE" }
    if (($lines -join "`n") -cne ($inventory.Catalog -join "`n")) {
        return "results: --catalog differs: $($lines -join ', ')"
    }
}

function Invoke-LauncherRetention {
    $diskSampler.State.stop = $true
    try {
        . "$PSScriptRoot/retention.ps1"
        Invoke-RunRetention -DataRoot $data -Subjects $subjects -Keep $KeepRuns -CurrentRun $runId `
            -ReportTiming:($Command -eq 'startup') | Out-Host
    } catch [Management.Automation.PipelineStoppedException] {
        throw
    } catch {
        Write-Warning "Run retention could not finish: $($_.Exception.Message)" -WarningAction Continue
    }
}

$startedAt = [DateTime]::UtcNow
$isAddonRun = $Command -in 'addons','check'
if (($isAddonRun -or $Command -eq 'abi') -and !$IsWindows) { throw 'The addon toolchain currently targets Windows x64.' }
if ($Command -eq 'world' -and !$IsWindows) { throw 'The world check currently targets Windows x64.' }
if ($isAddonRun) {
    # A language the catalog lacks stays expected, so its package fails instead of vanishing.
    $requested = if ($Language) { @($targets.Id) } else { @($inventory.Languages) }
    $addonPackages = @($addonPackages | Where-Object { $_.Language -in $requested })
}
if (!$Addon -and $Command -in 'check', 'abi') {
    $selectedLanguages = if ($Language) { @($targets.Id) } else { @() }
    $selectionProblems = @(Compare-MovementSelection $addonPackages $selectedLanguages)
    if ($selectionProblems) { throw ($selectionProblems -join [Environment]::NewLine) }
}
# Commands that run source checks and their controls; each prints PASS or FAIL per control.
$scriptRuns = @{
    layout = @{ Subject = 'workspace/discovery'; Suite = 'discovery'; Scripts = 'tests/layout.ps1', 'tests/discovery.ps1' }
    target = @{ Subject = 'workspace/target'; Suite = 'target-source', 'target-installed'; Scripts = @('tests/target.ps1') }
    consumers = @{ Subject = 'workspace/consumers'; Suite = 'consumers'; Scripts = @('tests/consumers.ps1') }
    'consumers-built' = @{ Subject = 'workspace/consumers-built'; Suite = 'consumers-built'; Scripts = @('tests/consumers-built.ps1') }
}
$subjects = if ($isAddonRun) {
    'workspace/addons'
    if ($Command -eq 'check') { 'game/runtime/addon-worker/build' }
    foreach ($addonPackage in $addonPackages) { $addonPackage.Path }
} elseif ($Command -eq 'website') { 'website/build' }
elseif ($scriptRuns.ContainsKey($Command)) { $scriptRuns[$Command].Subject }
elseif ($Command -eq 'startup') { "$($experience[0].Path)/startup" }
elseif ($Command -eq 'abi') { 'game/runtime/addon-worker/abi', 'game/runtime/addon-worker/build' + $addonPackages.Path }
elseif ($Command -eq 'world') { 'game/platform/world' }
elseif ($focusedServer) { 'workspace/test-server/focused' }
elseif ($Command -eq 'test-server') { "workspace/test-server/$Addon" }
else { "workspace/$Command" }
$runId = New-RunId $startedAt $subjects -Label $RunLabel
$diskSampler = Start-DiskSampler $root
# Git also searches upward. Without its own repository this folder would record another checkout's commit.
$prefix = git -C $root rev-parse --show-prefix
if ($LASTEXITCODE -or $prefix) { throw "$root is not the top of a Git checkout, so a run cannot name its commit." }
$sourceIdentity = [ordered]@{
    commit = git -C $root rev-parse HEAD
    dirty = [bool](git --no-optional-locks -C $root status --porcelain | Select-Object -First 1)
    diffSha256 = Get-DiffIdentity $root
    hostOs = [Runtime.InteropServices.RuntimeInformation]::OSDescription
    target = $pin.Target
    features = if ($Command -eq 'test-server') { 'server, no default features' }
        elseif ($Steam) { 'default,steam' } else { 'default' }
    freeBytesBefore = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root)).AvailableFreeSpace
    rustPinSha256 = (Get-FileHash -LiteralPath "$PSScriptRoot/windows/rust.psd1").Hash
    toolPinsSha256 = (Get-FileHash -LiteralPath "$PSScriptRoot/windows/packages.psd1").Hash
}
Write-Host "WRECKSHOP $Command run $runId"

if ($scriptRuns.ContainsKey($Command)) {
    $run = $scriptRuns[$Command]
    $runPaths = Get-RunPaths $run.Subject
    $receipt = New-RunReceipt $run.Subject $launcherInvocation
    if ($Command -eq 'target') {
        $receipt.build.role = 'checks of the installed tools and the last build'
        $receipt.build.artifacts = [ordered]@{}
        foreach ($name in 'wreckshop', 'wreckshop-worker') {
            $receipt.build.artifacts[$name] = Get-ArtifactHash "$data/build/debug/$name.exe"
        }
    } else {
        $receipt.build.role = 'source checks'
        $receipt.build.artifacts = 'missing: this command builds nothing'
    }
    $receipt.build.compiler = 'missing: this command compiles nothing'
    $receipt.build.linker = 'missing: this command links nothing'
    [void][IO.Directory]::CreateDirectory($runPaths.logs)
    $log = "$($runPaths.logs)/validation.log"
    $expected = @($inventory.Suites | Where-Object Id -cin $run.Suite | ForEach-Object Cases)
    $executed = @()
    try {
        $receipt.inputPaths = @(if ($Command -eq 'target') { Get-TargetInputs $root } else { Get-LayoutInputs $inventory })
        if ($Command -eq 'consumers') {
            . "$PSScriptRoot/consumers.ps1"
            $required = @($receipt.inputPaths) + @('README.md', 'AGENTS.md', 'CLAUDE.md',
                'THIRD-PARTY-NOTICES.md', 'documents', 'editor', 'markdowns')
            $receipt.inputPaths = @(Get-CheckoutInputs $root $required)
            # Open work keeps the result from reading as an R0 pass.
            $open = @(Get-OpenWork (Get-ConsumerList))
            $receipt.r0 = $open ? 'incomplete' : 'complete'
            $receipt.skipped = @($open | ForEach-Object { @{ what = $_; reason = 'R0 is incomplete' } })
        } elseif ($Command -eq 'consumers-built') {
            . "$PSScriptRoot/consumers.ps1"
            $receipt.build.role = 'built artifacts'
            $receipt.expected = Get-ExpectedHash (Get-ConsumerList)
        }
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        Set-Content -LiteralPath $log -Value "$Command checks"
        foreach ($script in $run.Scripts) {
            & "$PSScriptRoot/$script" *>&1 | Tee-Object -FilePath $log -Append | Out-Host
        }
        $executed = @(Select-String -LiteralPath $log -CaseSensitive -Pattern '^(?:PASS|FAIL) (\S+)$' |
            ForEach-Object { $_.Matches[0].Value.Split(' ')[1] })
        $passed = @(Select-String -LiteralPath $log -CaseSensitive -Pattern '^PASS (\S+)$')
        # A named result of a closing check reads this list.
        $receipt.checks = @($passed | ForEach-Object { $_.Matches[0].Groups[1].Value })
        $receipt.counts = @{ expected = $expected.Count; executed = $executed.Count; passed = $passed.Count
            failed = $executed.Count - $passed.Count; skipped = @($receipt.skipped).Count }
        $receipt.result = 'pass'
        $receipt.exitCode = 0
        $problems = @(Compare-Cases $expected $executed)
        if ($passed.Count -ne $executed.Count) { $problems += 'results: a control failed' }
        Set-CaseResult $receipt $problems
        if ($receipt.result -eq 'pass' -and $receipt.r0 -eq 'incomplete') {
            $receipt.result = 'blocked'
            $receipt.exitCode = 1
            "R0 incomplete: $($receipt.skipped.what -join '; ')" | Tee-Object -FilePath $log -Append | Out-Host
        }
    } catch {
        $receipt.result = 'fail'
        $receipt.exitCode = 1
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $log -Append | Out-Host
    } finally { Write-RunReceipt $runPaths $receipt }
    Invoke-LauncherRetention
    if ($receipt.result -ne 'pass') { throw "$Command $($receipt.result). See .data/logs/$($run.Subject)/$runId." }
    return
}

if ($Command -eq 'abi') {
    . "$PSScriptRoot/addons/build.ps1"
    . "$PSScriptRoot/tests/abi.ps1"
    # Build-Addons records each child beside this run.
    $matrixPaths = Get-RunPaths $subjects[0]
    $receipt = New-RunReceipt $subjects[0] $launcherInvocation
    $receipt.build.role = 'addon-worker and every guest'
    $receipt.required = 'compiler', 'linker', 'artifacts'
    [void][IO.Directory]::CreateDirectory($matrixPaths.logs)
    $log = "$($matrixPaths.logs)/test.log"
    try {
        # A refused toolchain must leave a failed receipt.
        $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
        $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
        $receipt.inputPaths = @(Get-AbiInputs)
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        if ((Invoke-CargoRun $subjects[1] @('build', '-p', 'wreckshop-worker')) -ne 'pass') { throw 'The worker build failed.' }
        $worker = Get-ArtifactHash "$data/build/debug/wreckshop-worker.exe"
        $children = @(Invoke-InWorkspace { Build-Addons -Packages $addonPackages -Targets $targets -Inventory $inventory -Verify })
        $childProblems = @(Compare-Cases @($addonPackages.Id) @($children | ForEach-Object { $_.addon }))
        # Read what each guest left on disk instead of trusting the list just returned.
        $guests = foreach ($addonPackage in $addonPackages) {
            $runPaths = Get-RunPaths $addonPackage.Path
            $child = "$($runPaths.validation)/result.json"
            $guest = [ordered]@{ addon = $addonPackage.Id; result = 'not run' }
            $matchesForGuest = @($children | Where-Object { $_.addon -is [string] -and $_.addon -ceq $addonPackage.Id })
            if ($matchesForGuest.Count -eq 1 -and (Test-Path -LiteralPath $child -PathType Leaf)) {
                $result = Get-Content -LiteralPath $child -Raw | ConvertFrom-Json -NoEnumerate
                if ($result -isnot [pscustomobject] -or $result.result -isnot [string]) { throw "results: $($addonPackage.Id) invalid child result" }
                $guest.entered = ($result.counts.started -is [long] -and $result.counts.started -eq 1)
                if ($result.result -ceq 'pass') {
                    $target = @($targets | Where-Object Id -ceq $addonPackage.Language)
                    if ($target.Count -ne 1) { throw "results: $($addonPackage.Id) expected one compiler target" }
                    $relative = Get-RunRelativePath $matrixPaths.validation $child
                    Assert-AbiChild $receipt $addonPackage $target[0] $matchesForGuest[0] $result $runPaths $relative $worker
                }
                $guest.result = $result.result
                $guest.error = $result.error
                $guest.profile = $result.profile
                $guest.receipt = Get-RunRelativePath $matrixPaths.validation $child
                $guest.moduleSha256 = $result.moduleSha256
                $guest.artifactSha256 = $result.artifactSha256
                $guest.workerSha256 = $result.workerSha256
                $guest.testLogSha256 = $result.testLogSha256
                $guestLog = "$($runPaths.logs)/test.log"
                $guest.log = @(if ($result.result -ceq 'pass') {
                    Read-GuestWorkerLog $addonPackage.Id $guestLog $result.testLogSha256
                } else { Get-Content -LiteralPath $guestLog -ErrorAction SilentlyContinue })
            }
            $guest
        }
        $cargoArgs = @('test', '-p', 'wreckshop-worker', '--locked')
        if ($Offline) { $cargoArgs += '--offline' }
        "cargo $($cargoArgs -join ' ')" | Set-Content -LiteralPath $log
        & "$PSScriptRoot/cargo.ps1" @cargoArgs 2>&1 | Tee-Object -FilePath $log -Append | Out-Host
        $receipt.exitCode = $LASTEXITCODE
        $lines = @(Get-Content -LiteralPath $log)
        $artifacts = Get-TestArtifacts $lines
        if ($artifacts -is [string]) { throw "build.artifacts $artifacts" }
        $artifacts['wreckshop-worker'] = $worker
        $receipt.build.artifacts = $artifacts
        $receipt.result = if ($receipt.exitCode) { 'fail' } else { 'pass' }
        $abiProblems = @(Compare-AbiRun $inventory $guests $lines $receipt | Where-Object { $_ })
        Set-CaseResult $receipt @(($childProblems + $abiProblems) | Select-Object -Unique)
        foreach ($guest in $guests) { $guest.Remove('log') }
        $receipt.guests = @($guests)
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $receipt.result = 'fail'
        $receipt.exitCode = 1
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $log -Append | Out-Host
    } finally { Write-RunReceipt $matrixPaths $receipt }
    Invoke-LauncherRetention
    if ($receipt.result -ne 'pass') { throw "ABI $($receipt.result). See .data/validation/$($subjects[0])/$runId/result.json." }
    Write-Host "ABI v2 verified: $($receipt.counts.passed) of $($receipt.counts.expected) cases, $($receipt.counts.guests) guests."
    return
}

if ($Command -eq 'world') {
    . "$PSScriptRoot/tests/world.ps1"
    try { Invoke-WorldCheck $inventory }
    finally { Invoke-LauncherRetention }
    return
}

if ($Command -eq 'startup') {
    $startupPaths = Get-RunPaths $subjects
    $receipt = New-RunReceipt $subjects $launcherInvocation
    $startupSuite = $inventory.Suites | Where-Object Id -ceq 'startup'
    $expected = @($startupSuite.Pass) + @($startupSuite.Refused) + @($startupSuite.Control)
    [void][IO.Directory]::CreateDirectory($startupPaths.logs)
    $buildLog = "$($startupPaths.logs)/build.log"
    $testLog = "$($startupPaths.logs)/test.log"
    $cargoFlags = @('--locked', '-p', 'wreckshop')
    if ($Offline) { $cargoFlags += '--offline' }
    $receipt.build.role = 'client executable, started without a window'
    $receipt.required = 'compiler', 'linker', 'artifacts'
    try {
        $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
        $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
        $receipt.inputPaths = @(Get-WorkspaceInputs; 'tools/tests/startup.ps1', 'tools/tests/ProcessTree.cs', 'tools/retention.ps1')
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        $declared = (Read-Manifest $root "$($experience[0].Path)/tests/validation.toml").suite
        if ($declared -cne 'startup') { throw "inventory: unknown suite $declared in $($experience[0].Path)" }
        & "$PSScriptRoot/cargo.ps1" build @cargoFlags 2>&1 | Tee-Object -FilePath $buildLog | Out-Host
        if ($LASTEXITCODE) { throw "Cargo build failed with code $LASTEXITCODE" }
        $dependencies = @(& "$PSScriptRoot/cargo.ps1" tree @cargoFlags --prefix none --edges normal)
        if ($LASTEXITCODE) { throw 'Cargo could not list the dependencies.' }
        $program = "$data/build/debug/wreckshop.exe"
        $receipt.build.artifacts = [ordered]@{ wreckshop = Get-ArtifactHash $program }
        & "$PSScriptRoot/tests/startup.ps1" -Program $program -Dependencies $dependencies -Work $startupPaths.testing *>&1 |
            Tee-Object -FilePath $testLog | Out-Host
        $receipt.result = 'pass'
        $receipt.exitCode = 0
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        $receipt.result = 'fail'
        $receipt.exitCode = 1
        $receipt.error = $_.Exception.Message
        $receipt.error | Tee-Object -FilePath $testLog -Append | Out-Host
    } finally {
        if (Test-Path -LiteralPath $testLog) {
            $executed = @(Select-String -LiteralPath $testLog -CaseSensitive -Pattern '^(PASS|FAIL) (\S+)$')
            $passed = @($executed | Where-Object { $_.Matches[0].Groups[1].Value -ceq 'PASS' })
            $receipt.counts = @{ expected = $expected.Count; executed = $executed.Count; passed = $passed.Count
                failed = $executed.Count - $passed.Count; skipped = 0 }
            if ($receipt.result -eq 'pass') {
                Set-CaseResult $receipt @(Compare-Cases $expected @($passed | ForEach-Object { $_.Matches[0].Groups[2].Value }))
            }
        }
        Write-RunReceipt $startupPaths $receipt
    }
    Invoke-LauncherRetention
    if ($receipt.result -ne 'pass') { throw "Startup $($receipt.result). See .data/logs/$subjects/$runId." }
    return
}

if ($Command -eq 'website') {
    . "$PSScriptRoot/website/build.ps1"
    try { Invoke-InWorkspace { Build-Website } }
    finally { Invoke-LauncherRetention }
    return
}

if ($Command -eq 'test-server') {
    $serverResult = Invoke-CargoRun $subjects @('test', '-p', 'wreckshop', '--no-default-features', '--features', 'server', '--bin', 'wreckshop') $serverCases
    if ($serverResult -in 'pass','fail') { Invoke-LauncherRetention }
    if ($serverResult -ne 'pass') { throw "Server test $Addon $serverResult. See .data/logs/$subjects/$runId." }
    return
}

if (!$isAddonRun) {
    $workspaceArgs = @($Command, '--workspace')
    if ($Steam) { $workspaceArgs += @('--features', 'wreckshop/steam') }
    $workspaceResult = Invoke-CargoRun "workspace/$Command" $workspaceArgs
    if ($workspaceResult -in 'pass','fail') { Invoke-LauncherRetention }
    if ($workspaceResult -ne 'pass') {
        throw "Cargo $Command $workspaceResult. See .data/logs/workspace/$Command/$runId."
    }
    return
}

$matrixPaths = Get-RunPaths 'workspace/addons'
$matrix = New-RunReceipt 'workspace/addons' $launcherInvocation
$matrix.children = @()
$matrix.build.role = 'addon matrix'
$matrix.build.compiler = 'missing: recorded per package in the child receipts'
$matrix.build.linker = 'missing: recorded per package in the child receipts'
$matrix.build.artifacts = 'missing: recorded per package in the child receipts'
try {
    $blockedBy = $null
    if ($Command -eq 'check') {
        $workerPaths = Get-RunPaths 'game/runtime/addon-worker/build'
        $workerReceipt = "$($workerPaths.validation)/result.json"
        $matrix.worker = Get-RunRelativePath $matrixPaths.validation $workerReceipt
        $workerResult = Invoke-CargoRun 'game/runtime/addon-worker/build' @('build', '-p', 'wreckshop-worker')
        if ($workerResult -eq 'interrupted') { throw [OperationCanceledException]::new('Worker build interrupted.') }
        if ($workerResult -ne 'pass') {
            $blockedBy = $workerReceipt
        }
    }
    . "$PSScriptRoot/addons/build.ps1"
    $matrix.children = @(Invoke-InWorkspace {
        Build-Addons -Packages $addonPackages -Targets $targets -Inventory $inventory `
            -Verify:($Command -eq 'check') -Rebuild:$Rebuild -BlockedBy $blockedBy
    })
    $matrix.counts = @{
        expected = $addonPackages.Count
        selected = $addonPackages.Count
        executed = @($matrix.children | Where-Object result -in 'pass', 'fail').Count
        passed = @($matrix.children | Where-Object result -eq 'pass').Count
        failed = @($matrix.children | Where-Object result -eq 'fail').Count
        blocked = @($matrix.children | Where-Object result -eq 'blocked').Count
    }
    $interrupted = $matrix.children | Where-Object result -eq 'interrupted' | Select-Object -First 1
    if ($interrupted) { $matrix.result = 'interrupted' }
    elseif ($blockedBy) { $matrix.result = 'blocked' }
    elseif ($matrix.counts.passed -eq $addonPackages.Count) { $matrix.result = 'pass' }
    else { $matrix.result = 'fail' }
    $matrix.exitCode = if ($matrix.result -eq 'pass') { 0 } else { 1 }
    if ($matrix.result -eq 'pass') {
        Set-CaseResult $matrix @(Compare-Cases @($addonPackages.Id) @($matrix.children | ForEach-Object { $_.addon }))
    }
} catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
    throw
} catch {
    $matrix.result = 'fail'
    $matrix.exitCode = 1
    $matrix.error = $_.Exception.Message
    throw
} finally {
    Write-RunReceipt $matrixPaths $matrix
}
if ($matrix.result -in 'pass','fail','blocked' -and $matrix.children.Count -eq $addonPackages.Count) {
    Invoke-LauncherRetention
}
if ($matrix.exitCode) {
    throw "Addon $Command $($matrix.result). See .data/validation/workspace/addons/$runId/result.json."
}
$verb = if ($Command -eq 'check') { 'Verified' } else { 'Built' }
Write-Host "$verb $($addonPackages.Count) addon(s) in .data/exports/addons."
