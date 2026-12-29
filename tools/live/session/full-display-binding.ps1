# Existing original public process outputs only. Never advance the session wait cursors.
function Read-FullDisplayLines($Path, [long]$Limit) {
    $stream = [IO.File]::Open($Path,'Open','Read','ReadWrite')
    try {
        $length = $stream.Length
        if ($length -gt 67108864) { throw 'Oversized Full display observation file' }
        $bytes = [IO.BinaryReader]::new($stream).ReadBytes([int]$length)
        if ($bytes.Length -ne $length) { throw 'Full display observation changed within its snapshot' }
    } finally { $stream.Dispose() }
    $newline = [Array]::LastIndexOf($bytes,[byte]10)
    if ($bytes.Length - $newline - 1 -gt 65536) { throw 'Oversized Full display incomplete row' }
    if ($newline -lt 0) { return }
    $utf8 = [Text.UTF8Encoding]::new($false,$true)
    $lines = $utf8.GetString($bytes,0,$newline).Split([char]10)
    for ($i=0; $i -lt $lines.Count -and $i -lt $Limit; $i++) {
        if ($lines[$i].Length -gt 65536) { throw 'Oversized Full display observation' }
        $line = $lines[$i].TrimEnd([char]13)
        if ($i -eq 0) { $line = $line.TrimStart([char]0xfeff) }
        $line
    }
}

function New-LiveFullDisplayBinding($Run, $Journal, $Recipients, $Plan) {
    $sourceTick = Get-LiveViewerDisplayInteger $Run.AnchorSourceTick 'base source'
    $lead = Get-LiveViewerDisplayInteger $Run.AnchorLeadTicks 'base lead' 2700
    $anchor = Get-LiveViewerDisplayInteger $Run.AnchorTick 'accepted base'
    if ($anchor - $sourceTick -ne $lead) { throw 'Full display base differs' }
    $plain = $Plan.Clone()
    $plain.Remove('FullDisplay')
    $expected = New-LiveFullDisplaySchedule $plain $anchor
    if (($Plan.FullDisplay | ConvertTo-Json -Compress -Depth 6) -cne ($expected | ConvertTo-Json -Compress -Depth 6)) {
        throw 'Full display plan differs'
    }
    $source = Get-LiveViewerDisplayOne @($Journal.Rows | Where-Object {
        $_.kind -ceq 'laneCommit' -and $_.tick -eq $sourceTick -and $_.snapshotStatus -ceq 'observed'
    }) 'Full display base commit'
    $null = Get-LiveViewerDisplayInteger $source.tick 'base commit tick'
    $observed = $Run.Clone()
    $observed.BodyId = Get-LiveViewerDisplayInteger $source.snapshot.bodyId 'base body'
    # Resolve A once per snapshot and give that same checked identity to B.
    $a = Read-LiveD29OriginalPlayer $observed $Journal $Recipients.A A $null
    $b = Get-LiveD29BoundRole $observed $Journal.Rows $Recipients.B B $a
    if ($Run.HostProcess -in @($a.Process,$b.Process) -or $a.BaselinePublication -ge $b.AdmissionSequence -or
        @($Journal.Rows | Where-Object { $_.kind -ceq 'retiredPeer' -and $_.epoch -in @($a.Epoch,$b.Epoch) }).Count) {
        throw 'Full display requires distinct live originals in order'
    }
    $settings = [ordered]@{
        run=[string]$Run.RunId; session=[string]$Run.SessionId; host=$Run.HostProcess
        viewer_b=$b.Player; anchor=$anchor; fences=[long[]]$expected.Requests.BeforeTick
        trigger_ticks=[long[]]$expected.Requests.WakeTick
    }
    @{
        Expected=$settings
        Admission=@{run=$settings.run;session=$settings.session;host=$settings.host
            player=$b.Player;tick=$b.AdmissionTick;sequence=$b.AdmissionSequence}
        Audiences=@{A=$a;B=$b}
        Sources=@{BaseSequence=$source.sequence;BodyId=$observed.BodyId;AnchorSourceTick=$sourceTick
            AnchorLeadTicks=$lead;Phases=@($Run.Phases | Where-Object { $_.signal -cin 'a-baseline','b-first-join' })}
    }
}

function Read-LiveFullDisplayBinding {
    param($Context, $Plan, $AnchorSource, $Lead, [switch] $AllowPendingPublication)
    if ($Context.mode -cne 'Full' -or $Context.ContainsKey('FullDisplayBinding') -or
        !$Context.phases.Count -or $Context.phases[-1].signal -cne 'b-first-join') { throw 'Full display binding out of phase' }
    $logs = $Context.paths.logs
    $roles = @{}
    $recipients = @{}
    foreach ($role in 'Host','A','B') {
        $child = Get-LiveViewerDisplayOne @($Context.children | Where-Object {
            $_.record.role -ceq $role -and $_.record.attempt -eq 1
        }) "Full original $role"
        if (![object]::ReferenceEquals($child.record,$Context.active[$role].record)) { throw 'Full original changed' }
        $record = $child.record
        if ($role -ceq 'Host') { $server = $record; continue }
        $roles[$role] = @{Role=$record.role;Attempt=$record.attempt;Process=$record.identity
            Log=$record.log;BaselineEpoch=$record.baselineEpoch}
        $signal = if ($role -ceq 'A') { 'a-baseline' } else { 'b-first-join' }
        $phase = Get-LiveViewerDisplayOne @($Context.phases | Where-Object signal -CEQ $signal) $signal
        $header = ConvertFrom-Json -AsHashtable -InputObject (Read-FullDisplayLines (Join-Path $logs $record.trace) 1)
        $lines = @(Read-FullDisplayLines (Join-Path $logs $record.log) $phase.line)
        $samples = @(Read-LiveProtocolClient $lines)
        if (!$samples.Count -or !$samples[0].baseline) { throw 'Full original first baseline missing' }
        $recipients[$role] = @{RunId=$header.runId;SessionId=$header.sessionId;Process=$header.process
            Header=$header;Log=$record.log;Observations=@{baseline=$samples[0]}}
    }
    $run = @{Mode=$Context.mode;RunId=$Context.identity;SessionId=$Context.identity;HostProcess=$server.identity
        AnchorTick=$Plan.AnchorTick;AnchorSourceTick=$AnchorSource;AnchorLeadTicks=$Lead;Roles=$roles;Phases=$Context.phases}
    $path = Join-Path $logs $server.authority
    $rows = [Collections.Generic.List[object]]::new()
    $header = $null
    Read-FullDisplayLines $path ([long]::MaxValue) | ForEach-Object {
        $row = ConvertFrom-Json -AsHashtable -InputObject $_
        if ($null -eq $header) { $header=$row } else { $rows.Add($row) }
    }
    $journal = @{Header=$header;Rows=$rows.ToArray()}
    try {
        $binding = New-LiveFullDisplayBinding $run $journal $recipients $Plan
    } catch {
        # EV59 validates the journal, original A, and B's registered client evidence first.
        # Its missing-or-duplicate diagnostics are pending only for an absent append-only B tail.
        $failure = $_.Exception.Message
        $admissionDiagnostic = 'Missing or duplicate viewer display B D29 timed admission'
        $publicationDiagnostic = 'Missing or duplicate viewer display B D29 baseline publication'
        if (!$AllowPendingPublication -or $failure -cnotin $admissionDiagnostic,$publicationDiagnostic) { throw }
        $baseline = $recipients.B.Observations.baseline
        $admissions = @($journal.Rows | Where-Object {
            $_.kind -ceq 'admittedPeer' -and $_.epoch -eq $baseline.epoch -and $null -ne $_.tick
        })
        if (($failure -ceq $admissionDiagnostic -and $admissions.Count) -or
            ($failure -ceq $publicationDiagnostic -and $admissions.Count -ne 1)) { throw }
        $peer = if ($admissions.Count) { $admissions[0].peer }
        $contradictions = @($journal.Rows | Where-Object {
            ($_.kind -ceq 'retiredPeer' -and $_.epoch -eq $baseline.epoch) -or
            ($_.kind -ceq 'publishState' -and (
                ($_.epoch -eq $baseline.epoch -and $_.tick -ge $baseline.tick) -or
                ($null -ne $peer -and $_.peer -eq $peer -and $_.tick -eq $baseline.tick)))
        })
        if ($contradictions.Count) { throw }
        return
    }
    $originalB = $binding.Audiences.B
    $publications = @($journal.Rows | Where-Object {
        $_.kind -ceq 'publishState' -and $_.tick -eq $originalB.BaselineTick -and
        ($_.epoch -eq $originalB.Epoch -or $_.peer -eq $originalB.Peer)
    })
    if ($publications.Count -ne 1) { throw 'Contradictory Full display B baseline publications' }
    $binding.Sources.Authority = $server.authority
    $binding.Sources.ClientHeaders = @($Context.active.A.record.trace,$Context.active.B.record.trace)
    $binding
}

function Wait-LiveFullDisplayBinding($Context, $Plan, $AnchorSource, $Lead) {
    $wake = Get-LiveScenarioTick $Plan.AnchorTick 1240
    $lastTick = $null
    while ($true) {
        Assert-LiveTime $Context
        $before = Get-LiveHostTick $Context
        if ($null -eq $before -or $before -ge $wake -or ($null -ne $lastTick -and $before -lt $lastTick)) {
            throw 'Full display baseline evidence is unavailable before the original wake'
        }
        $binding = Read-LiveFullDisplayBinding $Context $Plan $AnchorSource $Lead -AllowPendingPublication
        Assert-LiveTime $Context
        $after = Get-LiveHostTick $Context
        if ($null -eq $after -or $after -lt $before -or $after -ge $wake) {
            throw 'Full display baseline evidence is unavailable before the original wake'
        }
        if ($binding) { return $binding }
        $lastTick = $after
        Start-Sleep -Milliseconds 100
    }
}

# Only authored data is produced here. The fixture owner serializes it once and
# supplies the digest of those exact bytes to the actual native application.
function New-LiveFullDisplayApplicationRequest($Binding, [string] $ScenarioSha256) {
    if ($ScenarioSha256 -cnotmatch '\A[0-9A-F]{64}\z') { throw 'Full display scenario digest is missing' }
    $expected = $Binding.Expected
    $admission = $Binding.Admission
    $viewer = $Binding.Audiences.B
    $sources = $Binding.Sources
    $anchor = Get-LiveViewerDisplayInteger $expected.anchor 'Full display requested anchor'
    $sourceTick = Get-LiveViewerDisplayInteger $sources.AnchorSourceTick 'Full display committed base source'
    $lead = Get-LiveViewerDisplayInteger $sources.AnchorLeadTicks 'Full display original anchor lead' 2700
    $baseSequence = Get-LiveViewerDisplayInteger $sources.BaseSequence 'Full display base sequence'
    $admissionSequence = Get-LiveViewerDisplayInteger $admission.sequence 'Full display B admission sequence'
    $admissionTick = Get-LiveViewerDisplayInteger $admission.tick 'Full display B admission tick'
    $player = Get-LiveViewerDisplayInteger $viewer.Player 'Full display original B player'
    $hostIdentity = Get-LiveViewerDisplayInteger $expected.host 'Full display original Host'
    if ($anchor -gt ([long]::MaxValue - 1440) -or $anchor - $sourceTick -ne $lead -or
        $admissionSequence -le $baseSequence -or $admissionTick -ge $anchor + 1214 -or
        $expected.run -isnot [string] -or !$expected.run -or $expected.session -isnot [string] -or !$expected.session -or
        $admission.run -cne $expected.run -or $admission.session -cne $expected.session -or
        (Get-LiveViewerDisplayInteger $admission.host 'Full display admission Host') -ne $hostIdentity -or
        (Get-LiveViewerDisplayInteger $expected.viewer_b 'Full display authored B') -ne $player -or
        (Get-LiveViewerDisplayInteger $admission.player 'Full display admission B') -ne $player -or
        $viewer.Role -cne 'B' -or
        (Get-LiveViewerDisplayInteger $viewer.AdmissionSequence 'Full display B source sequence') -ne $admissionSequence -or
        (Get-LiveViewerDisplayInteger $viewer.AdmissionTick 'Full display B source tick') -ne $admissionTick) {
        throw 'Full display request differs from the independently bound originals'
    }
    $triggers = @($expected.trigger_ticks | ForEach-Object { Get-LiveViewerDisplayInteger $_ 'Full display authored wake' })
    $fences = @($expected.fences | ForEach-Object { Get-LiveViewerDisplayInteger $_ 'Full display authored fence' })
    if (($triggers -join '|') -cne "$($anchor+1240)|$($anchor+1320)|$($anchor+1400)" -or
        ($fences -join '|') -cne "$($anchor+1280)|$($anchor+1360)|$($anchor+1440)") {
        throw 'Full display request differs from the original wakes or fences'
    }
    [ordered]@{
        schemaVersion=1; mode='Full'; scenarioSha256=$ScenarioSha256
        expected=[ordered]@{run=$expected.run; session=$expected.session; host=$hostIdentity
            viewer_b=$player; anchor=$anchor; fences=[long[]]$fences; trigger_ticks=[long[]]$triggers}
        admission=[ordered]@{sequence=$admissionSequence; tick=$admissionTick; player=$player
            peer=(Get-LiveViewerDisplayInteger $viewer.Peer 'Full display original B peer')
            epoch=(Get-LiveViewerDisplayInteger $viewer.Epoch 'Full display original B epoch')}
        anchorSource=[ordered]@{sequence=$baseSequence; tick=$sourceTick}
        anchorLeadTicks=$lead
    }
}

# The owner supplies an independently recovered native event and original header.
# Request data is used only as the expected comparison value.
function Confirm-LiveFullDisplayApplicationEvent($Request, [string] $RequestSha256, $AuthorityHeader, $Event) {
    if ($null -eq $Event) { throw 'Actual Full display application event is unavailable' }
    if ($Event -isnot [Collections.IDictionary] -or $AuthorityHeader -isnot [Collections.IDictionary] -or
        $AuthorityHeader.kind -isnot [string] -or $AuthorityHeader.kind -cne 'authorityCapture' -or
        (Get-LiveViewerDisplayInteger $AuthorityHeader.schemaVersion 'Full display authority schema') -ne 1 -or
        [string](Get-LiveViewerDisplayInteger $AuthorityHeader.runId 'Full display authority run') -cne $Request.expected.run -or
        [string](Get-LiveViewerDisplayInteger $AuthorityHeader.sessionId 'Full display authority session') -cne $Request.expected.session -or
        (Get-LiveViewerDisplayInteger $AuthorityHeader.process 'Full display authority Host') -ne $Request.expected.host) {
        throw 'Full display application event is not from the original Host capture'
    }
    if ($RequestSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $Event.kind -isnot [string] -or $Event.kind -cne 'fullDisplaySettingsApplication' -or
        $Event.requestSha256 -isnot [string] -or $Event.requestSha256 -cne $RequestSha256 -or
        $Event.scenarioSha256 -isnot [string] -or $Event.scenarioSha256 -cne $Request.scenarioSha256) {
        throw 'Full display application event differs from the original request bytes'
    }
    $sequence = Get-LiveViewerDisplayInteger $Event.sequence 'Full display native verdict sequence'
    $tick = Get-LiveViewerDisplayInteger $Event.tick 'Full display native verdict tick'
    if ($sequence -le $Request.admission.sequence -or $sequence -le $Request.anchorSource.sequence -or
        $tick -lt $Request.admission.tick -or $tick -ge $Request.expected.trigger_ticks[0] -or
        (Get-LiveViewerDisplayInteger $Event.admissionSequence 'Full display verdict admission source') -ne $Request.admission.sequence -or
        (Get-LiveViewerDisplayInteger $Event.anchorSourceSequence 'Full display verdict base source') -ne $Request.anchorSource.sequence) {
        throw 'Full display application event is out of the original source order or wake window'
    }
    if ($Event.status -isnot [string] -or $Event.status -cne 'accepted') {
        throw 'Native Full display settings application was not accepted'
    }
    $actual = $Event.accepted
    if ($actual -isnot [Collections.IDictionary] -or
        $actual.run -isnot [string] -or $actual.run -cne $Request.expected.run -or
        $actual.session -isnot [string] -or $actual.session -cne $Request.expected.session) {
        throw 'Native accepted display settings are missing or foreign'
    }
    foreach ($key in 'host','viewer_b','anchor') {
        if ((Get-LiveViewerDisplayInteger $actual[$key] "Full display accepted $key") -ne $Request.expected[$key]) {
            throw "Native accepted display settings differ at $key"
        }
    }
    foreach ($key in 'fences','trigger_ticks') {
        $values = @($actual[$key] | ForEach-Object { Get-LiveViewerDisplayInteger $_ "Full display accepted $key" })
        if (($values -join '|') -cne ($Request.expected[$key] -join '|')) {
            throw "Native accepted display settings differ at $key"
        }
    }
    [ordered]@{AuthorityHeader=$AuthorityHeader; Event=$Event; Accepted=$actual}
}

# The selected startup owner supplies this match before Host startup. It does not
# arm a native app; the staged startup owner supplies its separate typed selection.
function Confirm-LiveFullDisplayStartup($Context, $OwnerHandoff, [string] $ScenarioSha256) {
    $selection = $OwnerHandoff.Selection
    if ($Context.mode -cne 'Full' -or $selection -isnot [Collections.IDictionary] -or
        $selection.Mode -cne 'Full' -or $ScenarioSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $selection.ScenarioSha256 -cne $ScenarioSha256 -or $OwnerHandoff.Submit -isnot [scriptblock] -or
        $selection.Run -isnot [long] -or $selection.Session -isnot [long] -or
        $selection.Run -le 0 -or $selection.Run -ne $Context.identity -or $selection.Session -ne $Context.identity -or
        $selection.HostProcess -isnot [long] -or $selection.HostProcess -le 0 -or @($Context.children).Count) {
        throw 'Missing matching reviewed ordinary Full startup handoff'
    }
    [ordered]@{
        Mode=$selection.Mode; ScenarioSha256=$selection.ScenarioSha256; Run=$selection.Run
        Session=$selection.Session; HostProcess=$selection.HostProcess
    }
}

function Submit-LiveFullDisplaySessionRequest($Context, $Binding, [scriptblock] $Submit) {
    $selection = $Context.FullDisplaySelection
    $request = $Context.FullDisplayRequest
    if ($Context.mode -cne 'Full' -or !$selection -or !$request -or !$Submit -or $Context.FullDisplayApplicationAttempted -or
        !$Context.phases.Count -or $Context.phases[-1].signal -cne 'b-first-join' -or $Context.phases[-1].attempt -ne 1 -or
        $Context.active.B.record.identity -ne $Binding.Audiences.B.Process -or
        $Context.active.Host.record.identity -ne $selection.HostProcess -or
        $request.expected.host -ne $selection.HostProcess -or $request.expected.run -cne [string]$selection.Run -or
        $request.expected.session -cne [string]$selection.Session -or $request.scenarioSha256 -cne $selection.ScenarioSha256) {
        throw 'Full display request lacks the same selected Host and original B readiness'
    }

    Assert-LiveTime $Context
    $before = Get-LiveHostTick $Context
    $wake = $request.expected.trigger_ticks[0]
    if ($null -eq $before -or $before -ge $wake) { throw 'Full display request is out of the original wake window' }
    $Context.FullDisplayApplicationAttempted = $true

    # The data owner returns an immutable submission and a deferred closed read.
    # A submitted request gives no native acceptance credit.
    $requestCopy = $request | ConvertTo-Json -Depth 8 -Compress -WarningAction Stop | ConvertFrom-Json -AsHashtable
    $selectionCopy = $selection | ConvertTo-Json -Depth 3 -Compress -WarningAction Stop | ConvertFrom-Json -AsHashtable
    $submitted = & $Submit $selectionCopy $requestCopy
    Assert-LiveTime $Context
    $after = Get-LiveHostTick $Context
    if ($null -eq $after -or $after -lt $before -or $after -ge $wake) {
        throw 'Full display submission returned outside the original wake window'
    }
    if ($submitted -isnot [Collections.IDictionary] -or $submitted.Count -ne 2 -or
        $submitted.RequestSha256 -isnot [string] -or $submitted.RequestSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
        $submitted.ReadClosed -isnot [scriptblock]) {
        throw 'Immutable Full display submission is unavailable'
    }
    [ordered]@{ RequestSha256=$submitted.RequestSha256; ReadClosed=$submitted.ReadClosed; EarliestApplicationTick=$before }
}

function Confirm-LiveFullDisplaySessionClosure($Context) {
    $selection = $Context.FullDisplaySelection
    $submitted = $Context.FullDisplaySubmission
    $hosts = @($Context.children | ForEach-Object { $_.record } | Where-Object role -CEQ Host)
    if (!$selection -or !$submitted -or $Context.active.Count -or $hosts.Count -ne 1 -or
        $hosts[0].identity -ne $selection.HostProcess -or $hosts[0].stop -cne 'Clean' -or
        $hosts[0].exit -isnot [int] -or $hosts[0].exit -ne 0 -or !$hosts[0].exitedAt) {
        throw 'Full display application requires the original closed Host'
    }
    if ($Context.FullDisplayClosureAttempted) { throw 'Full display application closure was already checked' }
    $Context.FullDisplayClosureAttempted = $true
    $readClosed = $submitted.ReadClosed
    $closed = & $readClosed
    if ($closed -isnot [Collections.IDictionary] -or $closed.Count -ne 4 -or
        $closed.AuthorityHeader -isnot [Collections.IDictionary] -or $closed.Event -isnot [Collections.IDictionary] -or
        $closed.Journal -isnot [Collections.IDictionary] -or $closed.Footer -isnot [Collections.IDictionary]) {
        throw 'Actual Full display result is unavailable after Host closure'
    }
    $footer = $closed.Footer
    foreach ($key in 'incompleteTicks','workerTelemetryDrops') {
        Assert-ObservationNumber $footer[$key] "Full display authority $key"
    }
    if ($footer.kind -isnot [string] -or $footer.kind -cne 'end' -or $footer.complete -isnot [bool] -or !$footer.complete -or
        $footer.stopComplete -isnot [bool] -or !$footer.stopComplete -or
        $footer.incompleteTicks -ne 0 -or $footer.workerTelemetryDrops -ne 0) {
        throw 'Missing complete Full display authority footer'
    }
    Assert-ObservationSequence $closed.Journal.Rows $footer.attempted $footer.written $footer.droppedRecords
    $application = [ordered]@{
        Request=$Context.FullDisplayRequest; RequestSha256=$submitted.RequestSha256; ScenarioSha256=$selection.ScenarioSha256
        AuthorityHeader=$closed.AuthorityHeader; Event=$closed.Event
    }
    # TB60 binds the persisted native row to the independently acquired original
    # event through ST38, including the exact original wake and source order.
    $actual = Confirm-LiveFullDisplaySettingsEvidence $application $Context.FullDisplayBinding $closed.Journal
    if ($actual.Event.tick -lt $submitted.EarliestApplicationTick) {
        throw 'Native Full display application predates the original submission window'
    }
    $application
}
