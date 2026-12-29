#Requires -Version 7.2

# The caller loads the verified scenario input, RP33 planner and TI56 trial-stage
# functions. This function projects reviewed plan data and does not run a session.
function New-LiveTrialApplicationPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string] $RepositoryRoot,
        [Parameter(Mandatory)][string] $Mode,
        [Parameter(Mandatory)][string] $RunName,
        [Parameter(Mandatory)][hashtable] $Plan,
        [Parameter(Mandatory)][Collections.IDictionary] $Pins,
        [Parameter(Mandatory)][Collections.IDictionary] $VerifiedStage,
        [Parameter(Mandatory)][Collections.IDictionary] $AnchorObservation
    )

    $root = [IO.Path]::GetFullPath($RepositoryRoot)
    $route = Get-LiveTrialRoute (Join-Path $root '.data/build') $Mode $RunName
    $profile = Get-LiveTrialProfile $route $root
    if ($Pins.TrialProfile.SupplementalGameplayProfileSha256 -cne $profile.SupplementalGameplayProfileSha256 -or
        $Pins.TrialProfile.Mode -cne $Mode -or $Pins.TrialProfile.Feature -cne $route.Feature -or
        $Pins.TrialProfile.ProjectSchema -ne $route.ProjectSchema -or $Pins.TrialProfile.FinalOffset -ne $route.FinalOffset -or
        $Pins.ScenarioSha256 -cne $profile.Files[0].Sha256 -or
        $Pins.PlannerSha256 -cne $profile.Files[1].Sha256) {
        throw 'Reviewed trial profile or first-playable inputs changed'
    }
    $identity = $VerifiedStage.ProjectIdentity
    if ([IO.Path]::GetFileName($VerifiedStage.RunPath) -cne $RunName -or
        $VerifiedStage.ManifestSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $VerifiedStage.ManifestSha256 -cne $Pins.StageManifestSha256 -or
        $identity.Schema -ne $route.ProjectSchema -or $identity.ProtocolSha256 -cne $Pins.ProtocolSha256 -or
        $Plan.ProtocolSha256 -cne $Pins.ProtocolSha256 -or $Plan.Commit -cne $Pins.Commit) {
        throw 'Selected trial stage, protocol or plan identity differs'
    }
    if ($VerifiedStage.Programs.Count -ne 3 -or $Pins.RoleArtifacts.Count -ne 3) {
        throw 'Require the three verified trial role artifacts'
    }
    foreach ($role in 'client','server','worker') {
        $path = [IO.Path]::GetRelativePath($root,$route.Programs[$role]).Replace('\','/')
        $staged = @($VerifiedStage.Programs | Where-Object Role -CEQ $role)
        $pinned = @($Pins.RoleArtifacts | Where-Object Role -CEQ $role)
        $sha256 = $Pins.ArtifactSha256[$role]
        if ($staged.Count -ne 1 -or $pinned.Count -ne 1 -or $staged[0].Path -cne $path -or $pinned[0].Path -cne $path -or
            $staged[0].Length -le 0 -or $staged[0].Length -ne $pinned[0].Length -or
            $sha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $staged[0].Sha256 -cne $sha256 -or
            $pinned[0].Sha256 -cne $sha256 -or $VerifiedStage.ArtifactSha256[$role] -cne $sha256 -or
            $Plan.ArtifactSha256[$role] -cne $sha256) { throw "Selected trial $role artifact differs" }
    }
    if ($Pins.ArtifactSha256.module -cnotmatch '\A[0-9A-F]{64}\z' -or
        $Plan.ArtifactSha256.module -cne $Pins.ArtifactSha256.module -or
        $VerifiedStage.ArtifactSha256.module -cne $Pins.ArtifactSha256.module) {
        throw 'Selected trial movement module differs'
    }

    $candidate = New-LiveSupplementalGameplayPlan -Plan $Plan -Mode $Mode -AnchorObservation $AnchorObservation -TrialPins $profile
    $author = ConvertTo-LiveSupplementalGameplayAdapter -Candidate $candidate
    $segment = $candidate.Projection.SegmentAnchorTick
    $leg = if ($candidate.Leg -ceq 'zero') { 'Zero' } else { 'Impaired' }
    $roles = [ordered]@{}
    foreach ($role in 'Host','A','B') {
        $image = if ($role -ceq 'Host') { 'server' } else { 'client' }
        $roles[$role] = [ordered]@{
            Role=$role; Attempt=1; ApplicationLeg=$leg; SegmentTick=$segment
            Image=$route.Programs[$image]; ImageSha256=$Pins.ArtifactSha256[$image]
        }
    }
    $roles.Host.WorkerImage = $route.Programs.worker
    $roles.Host.WorkerSha256 = $Pins.ArtifactSha256.worker
    $roles.A.Participant = 'A:1'
    $roles.A.Input = $author.Script
    $roles.B.Participant = 'B:1'
    $roles.B.Input = $null

    [ordered]@{
        Runnable=$false; RunName=$RunName; Mode=$Mode; Feature=$route.Feature; ProjectSchema=$route.ProjectSchema
        ApplicationLeg=$leg; SegmentTick=$segment; FinalTick=$candidate.FinalTick
        AnchorObservation=$candidate.AnchorObservation; TrialProfileSha256=$candidate.ProfileSha256
        StageManifestSha256=$VerifiedStage.ManifestSha256; ProtocolSha256=$identity.ProtocolSha256
        RoleInputs=$roles; AuthorPlan=$candidate; AuthorAdapter=$author
    }
}
