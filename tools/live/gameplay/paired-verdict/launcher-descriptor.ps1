#Requires -Version 7.2
# Public readback after collection. The caller loads the installed gameplay
# readers and public finish resolver and supplies each independently pinned file.
function Read-LiveTrialLauncherDescriptor {
    param(
        [Collections.IDictionary] $ReceiptFile,
        [Collections.IDictionary] $LauncherFile,
        [Collections.IDictionary] $AuthorityFile,
        [Collections.IDictionary] $Reviewed
    )

    if ($Reviewed.Leg -isnot [string]) { throw 'Descriptor requires exactly one reviewed selected leg.' }
    $mode = switch -CaseSensitive ($Reviewed.Leg) {
        zero { 'GameplayZero' }
        impaired { 'GameplayImpaired' }
        default { throw 'Descriptor requires exactly one reviewed selected leg.' }
    }
    foreach ($key in 'Run','Host','LauncherAnchor') {
        if (!(Test-LiveTrialFinishInteger $Reviewed[$key])) { throw "Missing reviewed selected $key." }
    }
    if ($Reviewed.RunId -isnot [string] -or !$Reviewed.RunId -or
        $Reviewed.PlanSha256 -isnot [string] -or $Reviewed.PlanSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $Reviewed.LauncherAnchor -gt [long]::MaxValue - 869) {
        throw 'Missing reviewed selected run, plan or anchor.'
    }

    $receipt = Read-EV47PinnedDocument $ReceiptFile.Path $ReceiptFile.Sha256 'selected terminal receipt'
    if ($receipt.run -isnot [string] -or $receipt.run -cne $Reviewed.RunId -or
        $receipt.mode -isnot [string] -or $receipt.mode -cne $mode -or
        $receipt.result -isnot [string] -or $receipt.result -cne 'pass' -or
        !(Test-LiveTrialFinishInteger $receipt.exitCode 0) -or $receipt.exitCode -ne 0 -or
        !(Test-LiveTrialFinishInteger $receipt.sessionId) -or $receipt.sessionId -ne $Reviewed.Run -or
        $receipt.evidenceLayer -isnot [string] -or $receipt.evidenceLayer -cne 'gameplay-trial-launcher-collection' -or
        $receipt.launcher -isnot [string] -or $receipt.launcher -cne 'launcher.json' -or
        $receipt.launcherSha256 -isnot [string] -or $receipt.launcherSha256 -cne $LauncherFile.Sha256 -or
        $receipt.materializedPlanSha256 -isnot [string] -or $receipt.materializedPlanSha256 -cne $Reviewed.PlanSha256) {
        throw 'Selected terminal receipt differs from the original reviewed launcher or run.'
    }
    if ($LauncherFile.Path -isnot [string] -or [IO.Path]::GetFileName($LauncherFile.Path) -cne 'launcher.json') {
        throw 'Selected launcher must be the original launcher.json.'
    }
    $launcher = Read-EV47PinnedDocument $LauncherFile.Path $LauncherFile.Sha256 'selected launcher'
    if (!(Test-LiveTrialFinishInteger $launcher.schemaVersion) -or $launcher.schemaVersion -ne 1 -or
        $launcher.mode -isnot [string] -or $launcher.mode -cne $mode -or
        $launcher.runId -isnot [string] -or $launcher.runId -cne $Reviewed.RunId -or
        !(Test-LiveTrialFinishInteger $launcher.sessionId) -or $launcher.sessionId -ne $Reviewed.Run -or
        !(Test-LiveTrialFinishInteger $launcher.anchorTick) -or $launcher.anchorTick -ne $Reviewed.LauncherAnchor -or
        $launcher.materializedPlanSha256 -isnot [string] -or $launcher.materializedPlanSha256 -cne $Reviewed.PlanSha256) {
        throw 'Selected launcher differs from the reviewed run, plan or anchor.'
    }
    $handoff = $launcher.trialHandoff
    if ($handoff -isnot [Collections.IDictionary] -or $handoff.status -isnot [string] -or $handoff.status -cne 'host-bound' -or
        $handoff.mode -isnot [string] -or $handoff.mode -cne $mode -or
        $handoff.run -isnot [string] -or $handoff.run -cne $Reviewed.RunId) {
        throw 'Original launcher trialHandoff is unavailable or belongs to another leg.'
    }
    $descriptor = [ordered]@{}
    foreach ($key in 'NormalIdentitySetup','DeadlinesMet','TerminalComplete') {
        if ($handoff[$key] -isnot [bool] -or !$handoff[$key]) { throw "Original launcher lacks true $key." }
        $descriptor[$key] = $handoff[$key]
    }

    $roles = $launcher.processes
    if ($roles -isnot [array] -or $roles.Count -ne 3) { throw 'Original launcher lacks the selected role terminals.' }
    $roleNames = 'Host','A','B'
    for ($index=0; $index -lt $roleNames.Count; $index++) {
        $role = $roles[$index]
        if ($role -isnot [Collections.IDictionary] -or $role.role -isnot [string] -or $role.role -cne $roleNames[$index] -or
            $role.stop -isnot [string] -or $role.stop -cne 'Clean' -or
            !(Test-LiveTrialFinishInteger $role.exit 0) -or $role.exit -ne 0 -or !$role.exitedAt) {
            throw 'Original launcher lacks the selected role terminals.'
        }
    }
    $hostRecord = $roles[0]
    $hostLeaf = 'host.trace.jsonl.authority.jsonl'
    if (!(Test-LiveTrialFinishInteger $hostRecord.identity) -or $hostRecord.identity -ne $Reviewed.Host -or
        $hostRecord.authority -isnot [string] -or $hostRecord.authority -cne $hostLeaf -or
        $handoff.authorityLog -isnot [string] -or $handoff.authorityLog -cne $hostLeaf -or
        $AuthorityFile.Path -isnot [string] -or [IO.Path]::GetFileName($AuthorityFile.Path) -cne $hostLeaf -or
        $AuthorityFile.Sha256 -isnot [string] -or $AuthorityFile.Sha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $handoff.authoritySha256 -isnot [string] -or $handoff.authoritySha256 -cne $AuthorityFile.Sha256) {
        throw 'Original Host capture reference differs from the separate closed Host descriptor.'
    }

    $descriptor.observedFinish = $handoff.observedFinish
    if ($descriptor.observedFinish -isnot [Collections.IDictionary] -or
        $descriptor.observedFinish.AuthorityClosed -isnot [bool] -or !$descriptor.observedFinish.AuthorityClosed) {
        throw 'Original launcher observedFinish requires a closed authority journal.'
    }
    $closed = Resolve-LiveTrialPublicFinish -AuthorityRows (Read-SH29Lines $AuthorityFile Authority) -RunIdentity $Reviewed.Run -HostRecord $hostRecord -Mode $mode -RequireClosed -RequiredFinal @{
        FirstTick=$Reviewed.LauncherAnchor+812L; FinalTick=$Reviewed.LauncherAnchor+869L
    }
    Assert-SH31RetainedFinish @{Launcher=$descriptor} @{HostFinish=$closed}

    $descriptor.Baselines = $handoff.Baselines
    foreach ($role in 'A','B') {
        if ($descriptor.Baselines -isnot [Collections.IDictionary] -or
            $descriptor.Baselines[$role] -isnot [Collections.IDictionary] -or
            $descriptor.Baselines[$role].Record -isnot [Collections.IDictionary] -or
            $descriptor.Baselines[$role].Phase -isnot [Collections.IDictionary] -or
            $descriptor.Baselines[$role].Header -isnot [Collections.IDictionary]) {
            throw "Original launcher lacks the $role baseline projection."
        }
    }
    # SH32 still verifies physical stdout, join and client headers and performs the
    # independent worker, recipient and occurrence comparisons on original sources.
    $descriptor
}
