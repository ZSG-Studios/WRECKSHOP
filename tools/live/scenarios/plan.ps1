#Requires -Version 7.2
. "$PSScriptRoot/input.ps1"

function New-LiveScenarioPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable] $Scenario,
        [Parameter(Mandatory)][System.Collections.IDictionary] $Pins,
        [Parameter(Mandatory)][string] $ScratchDirectory,
        [Parameter(Mandatory)][ValidateRange(1,[long]::MaxValue)][long] $AnchorTick,
        [object] $FixtureCase
    )

    if ($Scenario.SchemaVersion -ne 1 -or $Scenario.Experience -cne 'movement' -or $Scenario.TickRateHz -ne 60 -or
        $Scenario.BeforeB -cne 'a-exit' -or $Scenario.Samples.Count -ne 25) {
        throw 'Expected the frozen first-playable scenario'
    }

    $hookSha = $Pins.HookSha256 ?? $Pins.ConnectionHooksSha256
    if ($Pins.HookSha256 -and $Pins.ConnectionHooksSha256 -and $Pins.HookSha256 -cne $Pins.ConnectionHooksSha256) {
        throw 'Conflicting connection-hook pins'
    }
    if ($Pins.Commit -cnotmatch '\A[0-9a-f]{40}\z' -or $Pins.ProtocolSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $hookSha -cnotmatch '\A[0-9A-F]{64}\z') { throw 'Require reviewed revision, protocol and connection-hook pins' }
    $artifactPins = [ordered]@{}
    foreach ($key in 'client','server','worker','module') {
        if ($Pins.ArtifactSha256 -isnot [System.Collections.IDictionary] -or
            $Pins.ArtifactSha256[$key] -cnotmatch '\A[0-9A-F]{64}\z') { throw "Require reviewed $key artifact pin" }
        $artifactPins[$key] = $Pins.ArtifactSha256[$key]
    }

    $roles = [ordered]@{'A:1'='A'; 'B:1'='B'; 'B:2'='BClean'; 'B:3'='BCrash'}
    $inputs = [ordered]@{}
    foreach ($participant in 'A:1','B:1','B:2') {
        $rows = @(Get-LiveScenarioInput $Scenario $participant $AnchorTick)
        if (!$rows.Count) { throw "Missing public inputs for $participant" }
        $inputs[$participant] = $rows
    }
    if ($Scenario.Scripts.Count -ne $inputs.Count) { throw 'Unexpected scenario input set' }

    $samples = @{}
    foreach ($sample in $Scenario.Samples) {
        if ($sample.Id -cnotmatch '\A[a-z][a-z0-9-]+\z' -or $samples.ContainsKey($sample.Id)) {
            throw "Invalid or duplicate checkpoint: $($sample.Id)"
        }
        $samples[$sample.Id] = $sample
    }
    $signals = [ordered]@{
        'host-ready' = @{Kind='HostReady'; SourceRole='Host'; Stream='trace'}
        'blank-menu-camera' = @{Kind='BlankMenuCamera'; SourceRole='Blank'}
    }
    $active = @{}
    $usedRoles = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $protected = [Collections.Generic.List[string]]::new()
    $waited = [Collections.Generic.List[string]]::new()
    $steps = foreach ($source in $Scenario.Steps) {
        $step = $source.Clone()
        if ($source.ContainsKey('Before')) {
            $step.BeforeTick = Get-LiveScenarioTick $AnchorTick $source.Before
            $step.Remove('Before')
        }
        switch -CaseSensitive ($source.Action) {
            'Start' {
                if ($active.ContainsKey($source.Role)) { throw "Role already active: $($source.Role)" }
                $processRole = $source.Role
                if ($source.Role -cin @('A','B')) {
                    if (!$active.ContainsKey('Host')) { throw 'Client start requires Host' }
                    $participant = '{0}:{1}' -f $source.Role,$source.Attempt
                    if ($roles.Keys -cnotcontains $participant) { throw "Unknown participant $participant" }
                    if ($source.Role -ceq 'B' -and !$waited.Contains($Scenario.BeforeB)) {
                        throw 'Require observed A exit checkpoint before starting B'
                    }
                    $processRole = $roles[$participant]
                    $requiredScript = if ($inputs.Contains($participant)) { $participant }
                    if ($source.Script -cne $requiredScript) { throw "Wrong script for $participant" }
                    $step.Player = $source.Role
                    $step.Participant = $participant
                    $step.Remove('Script')
                } elseif ($source.Role -cne 'Host' -or $usedRoles.Count) {
                    throw 'Movement sequence must start with one Host'
                }
                if (!$usedRoles.Add($processRole)) { throw "Duplicate process role $processRole" }
                $active[$source.Role] = @{Role=$processRole; Attempt=$source.Attempt}
                $step.Role = $processRole
            }
            'Wait' {
                $process = $active[$source.Role]
                if (!$process) { throw "Wait role is not active: $($source.Role)" }
                $step.Role = $process.Role
                if ($source.Signal -cne 'host-ready') {
                    $sample = $samples[$source.Signal]
                    if (!$sample -or $signals.Contains($source.Signal)) { throw "Unknown or repeated wait $($source.Signal)" }
                    $signal = @{SourceRole=$process.Role; Stream=if ($process.Role -ceq 'Host') { 'trace' } else { 'stdout' }}
                    if ($sample.ContainsKey('By')) {
                        if ($sample.Attempt -cne ('{0}:{1}' -f $source.Role,$process.Attempt)) {
                            throw "Baseline targets the wrong attempt: $($source.Signal)"
                        }
                        $signal.Kind = 'FirstBaseline'
                        $signal.Attempt = $process.Attempt
                        $signal.ByTick = Get-LiveScenarioTick $AnchorTick $sample.By
                    } else {
                        $signal.Kind = 'ConfirmedTick'
                        $signal.Tick = Get-LiveScenarioTick $AnchorTick $sample.Tick
                    }
                    if ($sample.ContainsKey('RequiresPeerExpiry')) {
                        $expiry = $sample.RequiresPeerExpiry
                        if ($source.Signal -cne 'b-crash-away' -or $expiry.Attempt -cne 'B:2' -or
                            $expiry.TimeoutSeconds -ne 10 -or $active.ContainsKey('B') -or $expiry.Before -ge $sample.Tick) {
                            throw 'Wrong crash expiry prerequisite'
                        }
                        $signal.Kind = 'ConfirmedTickAfterPeerExpiry'
                        $signal.RequiresPeerExpiry = @{
                            Player = 'B'
                            Attempt = 2
                            ProcessRole = $roles[$expiry.Attempt]
                            TimeoutSeconds = $expiry.TimeoutSeconds
                            BeforeTick = Get-LiveScenarioTick $AnchorTick $expiry.Before
                        }
                    }
                    $signals[$source.Signal] = $signal
                    $waited.Add($source.Signal)
                } elseif ($process.Role -cne 'Host') { throw 'Host readiness must come from Host' }
            }
            'Stop' {
                $process = $active[$source.Role]
                if (!$process -or $source.Attempt -ne $process.Attempt -or $source.Mode -cnotin @('Clean','Crash')) {
                    throw "Wrong stop for $($source.Role)"
                }
                $step.Role = $process.Role
                $active.Remove($source.Role)
            }
            'Control' {
                if ($source.Role -cne 'Host' -or !$active.ContainsKey('Host') -or !$samples.ContainsKey($source.Control) -or
                    !$step.ContainsKey('BeforeTick')) { throw "Invalid protected control $($source.Control)" }
                $step.Provider = 'Daybreak'
                $protected.Add($source.Control)
            }
            default { throw "Unknown scenario action: $($source.Action)" }
        }
        $step
    }
    if ($active.Count -or $usedRoles.Count -ne 5 -or
        ($waited -join '|') -cne ($Scenario.Samples.Id -join '|')) {
        throw 'Incomplete process sequence or reordered checkpoints'
    }

    $scratch = [IO.Path]::GetFullPath($ScratchDirectory)
    if ($PSBoundParameters.ContainsKey('FixtureCase')) {
        . "$PSScriptRoot/../../tests/multiplayer/fixture-slot.ps1"
        $testing = Get-ScenarioFixtureRoot $scratch $FixtureCase
    } elseif ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process') -or
              $env:WRECKSHOP_FIXTURE_TASK -or $env:WRECKSHOP_FIXTURE_RUN) {
        throw 'A scenario fixture requires its explicit registered case.'
    } else {
        $testing = [IO.Path]::GetFullPath("$PSScriptRoot/../../../.data/testing")
    }
    if (!$scratch.StartsWith($testing + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Use an existing run scratch directory below .data/testing'
    }
    for ($directory = [IO.DirectoryInfo]::new($scratch); $directory; $directory = $directory.Parent) {
        $item = Get-Item -LiteralPath $directory.FullName -Force -ErrorAction Stop
        if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Scenario scratch ancestor is not an ordinary directory: $($directory.FullName)"
        }
    }
    $inputDirectory = Join-Path $scratch 'scenario-inputs'
    $null = New-Item -ItemType Directory -Path $inputDirectory -ErrorAction Stop
    $scripts = [ordered]@{}
    foreach ($participant in $inputs.Keys) {
        $path = Join-Path $inputDirectory "$($roles[$participant]).txt"
        $bytes = [Text.Encoding]::ASCII.GetBytes(($inputs[$participant] -join [char]10) + [char]10)
        $file = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        try { $file.Write($bytes,0,$bytes.Length) } finally { $file.Dispose() }
        $scripts[$participant] = @{Path=$path; Sha256=(Get-FileHash -LiteralPath $path).Hash}
    }
    foreach ($step in $steps) {
        if ($step.Action -ceq 'Start' -and $step.Participant -and $scripts.Contains($step.Participant)) {
            $step.Script = $scripts[$step.Participant].Path
            $step.ScriptSha256 = $scripts[$step.Participant].Sha256
        }
    }

    @{
        SchemaVersion = $Scenario.SchemaVersion
        Subject = $Scenario.Subject
        Experience = $Scenario.Experience
        Commit = $Pins.Commit
        ProtocolSha256 = $Pins.ProtocolSha256
        ConnectionHooksSha256 = $hookSha
        ArtifactSha256 = $artifactPins
        BeforeB = $Scenario.BeforeB
        AnchorTick = $AnchorTick
        MinimumAnchorLeadTicks = $Scenario.MinimumAnchorLeadTicks
        BlankSteps = $Scenario.BlankSteps
        Steps = $steps
        Signals = $signals
        Scripts = $scripts
        ProtectedControls = $protected.ToArray()
    }
}

# Materialize only public input rows for a separate reviewed rejoin-variant owner.
function Get-LiveRejoinVariantInput([hashtable]$Registry,[string]$ProofId,[string]$Role,[long]$AnchorTick) {
    if ($Registry.SchemaVersion -ne 1 -or $Registry.Scope -cne 'windows-live-rejoin-variants' -or
        $Registry.Variants.Keys -cnotcontains $ProofId -or $Role -cnotin @('BOriginal','BReplacement')) {
        throw 'Unknown live rejoin proof or role'
    }
    $candidate = $Registry.Variants[$ProofId]
    $input = @{
        SchemaVersion = $Registry.SchemaVersion
        TickRateHz = $Registry.TickRateHz
        InputLeadTicks = $Registry.InputLeadTicks
        Scripts = $candidate.Scripts
    }
    Get-LiveScenarioInput $input $Role $AnchorTick
}
