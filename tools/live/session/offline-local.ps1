#Requires -Version 7.2
. "$PSScriptRoot/../scenarios/input.ps1"

function Select-LiveOfflineLocalPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable] $Plan,
        [Parameter(Mandatory)][hashtable] $Scenario,
        [Parameter(Mandatory)][string] $ScratchDirectory
    )

    if ($Scenario.SchemaVersion -ne 1 -or $Scenario.Experience -cne 'movement' -or
        $Scenario.TickRateHz -ne 60 -or $Scenario.InputLeadTicks -ne 6 -or
        $Scenario.BeforeB -cne 'a-exit' -or $Scenario.Samples.Count -ne 25 -or
        $Plan.Experience -cne $Scenario.Experience -or $Plan.Subject -cne $Scenario.Subject -or
        $Plan.BeforeB -cne $Scenario.BeforeB -or $Plan.AnchorTick -lt 1 -or
        $Plan.Signals['host-ready'].Kind -cne 'HostReady' -or $Plan.Signals['host-ready'].SourceRole -cne 'Host') {
        throw 'OfflineLocal needs the pinned, materialized first-playable plan'
    }

    $anchor = [long]$Plan.AnchorTick
    $fixture = @{
        SchemaVersion = $Scenario.SchemaVersion
        TickRateHz = $Scenario.TickRateHz
        InputLeadTicks = $Scenario.InputLeadTicks
        Scripts = @{
            'A:1' = @(
                @{ Tick = 30; Action = 'take' }
                @{ Tick = 812; Action = 'right'; Count = 5 }
            )
            'B:1' = @(
                @{ Tick = 850; Action = 'right' }
            )
        }
    }
    $inputs = [ordered]@{
        'A:1' = @(Get-LiveScenarioInput $fixture 'A:1' $anchor)
        'B:1' = @(Get-LiveScenarioInput $fixture 'B:1' $anchor)
    }

    $signals = [ordered]@{
        'host-ready' = $Plan.Signals['host-ready'].Clone()
        'offline-a-baseline' = @{ Kind='FirstBaseline'; SourceRole='A'; Stream='stdout'; Attempt=1; ByTick=(Get-LiveScenarioTick $anchor 20) }
        'offline-a-owned' = @{ Kind='ConfirmedTick'; SourceRole='A'; Stream='stdout'; Tick=(Get-LiveScenarioTick $anchor 184) }
        'offline-b-baseline' = @{ Kind='FirstBaseline'; SourceRole='B'; Stream='stdout'; Attempt=1; ByTick=(Get-LiveScenarioTick $anchor 784) }
    }
    # This is the case oracle. Only observations from the run can satisfy it.
    $expected = [ordered]@{
        'offline-a-baseline' = @{ Xmm=-100; Hits=0; Owner='none' }
        'offline-a-owned' = @{ Xmm=-100; Hits=0; Owner='A' }
        'offline-b-baseline' = @{ Xmm=-100; Hits=0; Owner='A' }
        'offline-accepted-812' = @{ Offset=812; Xmm=-90; Hits=0; Owner='A'; ContactBegan=$false; OfferedBy='A'; Sequence=2 }
        'offline-accepted-813' = @{ Offset=813; Xmm=-80; Hits=0; Owner='A'; ContactBegan=$false; OfferedBy='A'; Sequence=3 }
        'offline-accepted-814' = @{ Offset=814; Xmm=-70; Hits=0; Owner='A'; ContactBegan=$false; OfferedBy='A'; Sequence=4 }
        'offline-accepted-815' = @{ Offset=815; Xmm=-60; Hits=1; Owner='A'; ContactBegan=$true; OfferedBy='A'; Sequence=5 }
        'offline-accepted-816' = @{ Offset=816; Xmm=-50; Hits=1; Owner='A'; ContactBegan=$false; CueCommitted=$true; OfferedBy='A'; Sequence=6 }
        'offline-missing' = @{ Offset=817; Xmm=-50; Hits=1; Owner='A'; ContactBegan=$false }
        'offline-b-refused' = @{ Offset=850; Xmm=-50; Hits=1; Owner='A'; ContactBegan=$false; OfferedBy='B'; Sequence=1 }
        'offline-settled' = @{ Offset=856; Xmm=-50; Hits=1; Owner='A'; ContactBegan=$false }
    }
    $hostWaits = foreach ($id in $expected.Keys) {
        if ($expected[$id].ContainsKey('Offset')) {
            $signals[$id] = @{
                Kind='ConfirmedTick'; SourceRole='Host'; Stream='trace'
                Tick=(Get-LiveScenarioTick $anchor $expected[$id].Offset)
            }
            @{ Action='Wait'; Role='Host'; Signal=$id }
        }
    }

    $scratch = [IO.Path]::GetFullPath($ScratchDirectory)
    $testing = [IO.Path]::GetFullPath("$PSScriptRoot/../../../.data/testing")
    if (!$scratch.StartsWith($testing + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Use an existing OfflineLocal run scratch directory below .data/testing'
    }
    for ($directory = [IO.DirectoryInfo]::new($scratch); $directory; $directory = $directory.Parent) {
        $item = Get-Item -LiteralPath $directory.FullName -Force -ErrorAction Stop
        if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "OfflineLocal scratch ancestor is not an ordinary directory: $($directory.FullName)"
        }
    }
    $inputDirectory = Join-Path $scratch 'offline-local-inputs'
    $null = New-Item -ItemType Directory -Path $inputDirectory -ErrorAction Stop
    $scripts = [ordered]@{}
    foreach ($role in 'A','B') {
        $participant = "${role}:1"
        $path = Join-Path $inputDirectory "$role.txt"
        $bytes = [Text.Encoding]::ASCII.GetBytes(($inputs[$participant] -join [char]10) + [char]10)
        $file = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        try { $file.Write($bytes,0,$bytes.Length) } finally { $file.Dispose() }
        $scripts[$participant] = @{ Path=$path; Sha256=(Get-FileHash -LiteralPath $path).Hash }
    }

    $steps = @(
        @{ Action='Start'; Role='Host' }
        @{ Action='Wait'; Role='Host'; Signal='host-ready' }
        @{ Action='Start'; Role='A'; Player='A'; Attempt=1; Participant='A:1'; Script=$scripts['A:1'].Path; ScriptSha256=$scripts['A:1'].Sha256 }
        @{ Action='Wait'; Role='A'; Signal='offline-a-baseline' }
        @{ Action='Wait'; Role='A'; Signal='offline-a-owned' }
        @{ Action='Start'; Role='B'; Player='B'; Attempt=1; Participant='B:1'; Script=$scripts['B:1'].Path; ScriptSha256=$scripts['B:1'].Sha256 }
        @{ Action='Wait'; Role='B'; Signal='offline-b-baseline' }
        $hostWaits
        @{ Action='Stop'; Role='B'; Attempt=1; Mode='Clean' }
        @{ Action='Stop'; Role='A'; Attempt=1; Mode='Clean' }
        @{ Action='Stop'; Role='Host'; Mode='Clean' }
    )

    $local = $Plan.Clone()
    $local.Mode = 'OfflineLocal'
    $local.BeforeB = 'offline-a-owned'
    $local.Steps = $steps
    $local.Signals = $signals
    $local.Expected = $expected
    $local.Scripts = $scripts
    $local.BlankSteps = @()
    $local.ProtectedControls = @()
    $local
}
