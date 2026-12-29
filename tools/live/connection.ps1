#Requires -Version 7.2
# Local development only. Loading this file does not provision or start anything.
$state = @{ prepared=$false; issued=0; ordinals=@{A=0;B=0}; files=@{}; issuedEvidence=@{} }
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$invoke = {
    param([string]$Operation, $Context, [string]$Player, [long]$Ordinal, $Locator)
    $ErrorActionPreference = 'Stop'
    $issueGapOwner=$null
    try { if ($Operation -ceq 'Issue' -and $Context -is [hashtable] -and $Context.ContainsKey('_childPerformance')) { $issueGapOwner=$Context['_childPerformance'] } } catch {}
    if ($state.controlClientSource) { . ([scriptblock]::Create($state.controlClientSource)) }
    function Ordinary([string]$Path, [switch]$AbsentLeaf) {
        if (![IO.Path]::IsPathFullyQualified($Path) -or $Path -match '(^|[\\/])\.\.?([\\/]|$)') { throw 'Nonordinary development path' }
        $full = [IO.Path]::GetFullPath($Path)
        $chain = [Collections.Generic.List[string]]::new()
        for ($part=$full; $part; $part=[IO.Path]::GetDirectoryName($part)) { $chain.Add($part) }
        for ($i=$chain.Count-1; $i -ge 0; $i--) {
            if ($AbsentLeaf -and $i -eq 0 -and !(Test-Path -LiteralPath $chain[$i])) { continue }
            $item = Get-Item -LiteralPath $chain[$i] -Force
            if ($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Linked development path refused' }
        }
        return $full
    }
    function Under([string]$Path,[string]$Root) {
        $full = [IO.Path]::GetFullPath($Path)
        if (!$full.StartsWith($Root.TrimEnd([IO.Path]::DirectorySeparatorChar,[IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Development path escapes owned run' }
        return $full
    }
    function MarkIssueGap([int]$Tag,[int]$ResultCode=-1) {
        if ($Operation -cne 'Issue' -or !$issueGapOwner) { return }
        $sink=$issueGapOwner
        $attemptRecorded=$false; $rowRetained=$false
        try {
            if (![object]::ReferenceEquals($Context['_childPerformance'],$sink) -or
                ![object]::ReferenceEquals($sink.clock,$sink.gapClock) -or ![object]::ReferenceEquals($Context.clock,$sink.gapClock) -or
                $sink.gapAttempted -isnot [long] -or $sink.gapAttempted -lt 0 -or
                $sink.gapDropped -isnot [long] -or $sink.gapDropped -lt 0 -or
                $sink.gapAttempted -eq [long]::MaxValue) { throw 'Unavailable anonymous observer' }
            $sink.gapAttempted++
            $attemptRecorded=$true
            if ($sink.gapRows.Count -ge 2048) {
                $sink.gapUnavailable=$true
                if ($sink.gapDropped -lt [long]::MaxValue) { $sink.gapDropped++ }
                return
            }
            $tick=$sink.clock.ElapsedTicks
            if ($tick -isnot [long] -or $tick -lt 0 -or $sink.issueEnteredTicks -isnot [long] -or
                $tick -lt $sink.issueEnteredTicks -or ($null -ne $sink.gapLastTicks -and $tick -lt $sink.gapLastTicks) -or
                $sink.attempted -isnot [long] -or $sink.attempted -lt 0 -or $sink.attempted -gt 64 -or
                $Tag -lt 1 -or $Tag -gt 7 -or ($Tag -eq 3 -and $ResultCode -notin 0,1) -or
                ($Tag -ne 3 -and $ResultCode -ne -1)) { throw 'Unavailable anonymous sample' }
            $sink.gapRows.Add([ordered]@{ordinal=$sink.gapAttempted;tag=$Tag;ticks=$tick;childrenObserved=$sink.attempted;resultCode=$ResultCode})
            $rowRetained=$true
            $sink.gapLastTicks=$tick
        } catch {
            try {
                $sink.gapUnavailable=$true
                if($attemptRecorded -and !$rowRetained -and $sink.gapDropped -lt [long]::MaxValue){$sink.gapDropped++}
            } catch {}
        }
    }
    function BeginChildPerformance {
        $sink=$null
        try {
            if ($Context -isnot [hashtable] -or !$Context.ContainsKey('_childPerformance')) { return $null }
            $sink=$Context['_childPerformance']
            if ($sink.attempted -eq [long]::MaxValue) { $sink.unavailable=$true; return $null }
            $sink.attempted++
            if ($sink.rows.Count -ge 64) { $sink.dropped++; return $null }
            $row=[ordered]@{ordinal=$sink.attempted;constructionTicks=$null;startTicks=$null;handoffTicks=$null;waitTicks=$null;outputTicks=$null;cleanupTicks=$null;constructionOffsetTicks=$null;startOffsetTicks=$null;handoffOffsetTicks=$null;waitOffsetTicks=$null;outputOffsetTicks=$null;cleanupOffsetTicks=$null;clockUnavailable=$false}
            $sink.rows.Add($row)
            return @{sink=$sink;row=$row;marks=@{}}
        } catch { try { if ($sink) { $sink.unavailable=$true } } catch {}; return $null }
    }
    function MarkChildPerformance($Timing,[string]$Span,[bool]$End) {
        if (!$Timing) { return }
        try {
            if ($Span -cnotin @('constructionTicks','startTicks','handoffTicks','waitTicks','outputTicks','cleanupTicks')) { return }
            $now=$Timing.sink.clock.ElapsedTicks
            if (($now -isnot [long] -and $now -isnot [int]) -or $now -lt 0) { throw 'Unavailable timing clock' }
            if (!$End) {
                $parent=$Timing.sink.issueEnteredTicks
                if (($parent -isnot [long] -and $parent -isnot [int]) -or $parent -lt 0 -or $now -lt $parent) { throw 'Unavailable timing origin' }
                $Timing.row[$Span.Replace('Ticks','OffsetTicks')]=[long]$now-[long]$parent
                $Timing.marks[$Span]=[long]$now
                return
            }
            if (!$Timing.marks.ContainsKey($Span) -or $now -lt $Timing.marks[$Span]) { throw 'Unavailable timing interval' }
            $Timing.row[$Span]=[long]$now-$Timing.marks[$Span]
        } catch { try { $Timing.row.clockUnavailable=$true; $Timing.sink.unavailable=$true } catch {} }
    }
    function RecordPrivateBackendBody($Timing,[string]$Text) {
        if (!$Timing) { return }
        $sink=$Timing.sink; $attempted=$false; $retained=$false
        try {
            if ($sink.backendAttempted -isnot [long] -or $sink.backendAttempted -eq [long]::MaxValue) { throw 'Anonymous body observer unavailable' }
            $sink.backendAttempted++; $attempted=$true
            if ($sink.backendRows.Count -ge 64) { throw 'Anonymous body observer saturated' }
            $match=[regex]::Match($Text,'\AWS_PRIVATE_BODY_V1\|([0-9]{1,19})\|([0-9]{1,19})\r?\n\z')
            [long]$ticks=0;[long]$frequency=0
            if (!$match.Success -or ![long]::TryParse($match.Groups[1].Value,[ref]$ticks) -or
                ![long]::TryParse($match.Groups[2].Value,[ref]$frequency) -or $ticks -lt 0 -or $frequency -le 0) { throw 'Anonymous body observation absent' }
            $sink.backendRows.Add([ordered]@{ordinal=$Timing.row.ordinal;category='privateBackendBody';clock='private-child-stopwatch';elapsedTicks=$ticks;ticksPerSecond=$frequency})
            $retained=$true
        } catch {
            try { $sink.backendUnavailable=$true;if($attempted -and !$retained -and $sink.backendDropped -lt [long]::MaxValue){$sink.backendDropped++} } catch {}
        }
    }
    function RunPrivateChild([string]$Program,[string[]]$Arguments,[string]$Working,[byte[]]$InputBytes,[hashtable]$Environment) {
        $timing=BeginChildPerformance
        MarkChildPerformance $timing 'constructionTicks' $false
        $info = [Diagnostics.ProcessStartInfo]::new()
        $info.FileName=$Program; $info.WorkingDirectory=$Working
        $info.UseShellExecute=$false; $info.CreateNoWindow=$true; $info.WindowStyle='Hidden'
        $info.RedirectStandardInput=$true; $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true
        foreach ($argument in $Arguments) { $info.ArgumentList.Add($argument) }
        foreach ($key in $Environment.Keys) { $info.Environment[$key]=$Environment[$key] }
        [void]$info.Environment.Remove('WRECKSHOP_PRIVATE_BODY_OBSERVER')
        if ($Operation -ceq 'Issue' -and $timing) { $info.Environment['WRECKSHOP_PRIVATE_BODY_OBSERVER']='1' }
        $process = [Diagnostics.Process]::new(); $process.StartInfo=$info
        $memory = [IO.MemoryStream]::new()
        MarkChildPerformance $timing 'constructionTicks' $true
        $failureCategory='child-start-failed'
        try {
            $state.childUncertain=$true
            MarkChildPerformance $timing 'startTicks' $false
            try { if (!$process.Start()) { throw 'Private child did not start' } }
            finally { MarkChildPerformance $timing 'startTicks' $true }
            $failureCategory='child-handoff-failed'
            MarkChildPerformance $timing 'handoffTicks' $false
            try {
                $output = $process.StandardOutput.BaseStream.CopyToAsync($memory)
                $errorOutput = $process.StandardError.ReadToEndAsync()
                if ($InputBytes) { $process.StandardInput.BaseStream.Write($InputBytes,0,$InputBytes.Length) }
                $process.StandardInput.Close()
            } finally { MarkChildPerformance $timing 'handoffTicks' $true }
            $failureCategory='child-wait-failed'
            MarkChildPerformance $timing 'waitTicks' $false
            try {
                if (!$process.WaitForExit(10000)) {
                    $failureCategory='child-deadline-exceeded'
                    $process.Kill($true)
                    $state.childUncertain=!$process.WaitForExit(2000)
                    throw 'Private operation deadline exceeded'
                }
            } finally { MarkChildPerformance $timing 'waitTicks' $true }
            $state.childUncertain=$false
            $failureCategory='child-output-failed'
            MarkChildPerformance $timing 'outputTicks' $false
            try {
                $bodyText=$null
                try { $null=$output.GetAwaiter().GetResult(); $bodyText=$errorOutput.GetAwaiter().GetResult() }
                finally { RecordPrivateBackendBody $timing $bodyText }
            }
            finally { MarkChildPerformance $timing 'outputTicks' $true }
            $failureCategory='child-refused'
            if ($process.ExitCode -ne 0 -or $memory.Length -gt 4096) { throw 'Private operation refused' }
            return ,$memory.ToArray()
        } catch {
            if ($Operation -ceq 'Prepare') { try { $Context.startupFailureCategory=$failureCategory } catch {} }
            throw
        } finally {
            MarkChildPerformance $timing 'cleanupTicks' $false
            try { [Array]::Clear($memory.GetBuffer(),0,$memory.Capacity); $memory.Dispose(); $process.Dispose() }
            finally { MarkChildPerformance $timing 'cleanupTicks' $true }
        }
    }
    function Private([string]$Path,[string]$Mode,[byte[]]$Bytes=@()) {
        if ($Mode -ceq 'write-read' -and
            (![string]::Equals([IO.Path]::GetDirectoryName($Path),$state.directory,[StringComparison]::OrdinalIgnoreCase) -or
             [IO.Path]::GetFileName($Path) -cnotmatch '\Aissue-[1-8]\.request\z')) { throw 'Related request unit refused' }
        [void](MarkIssueGap 6)
        try { $null=Ordinary $Path -AbsentLeaf:($Mode -in @('directory','write','write-read')) }
        finally { [void](MarkIssueGap 7) }
        $name=[IO.Path]::GetFileName($Path)
        if ($Mode -in @('read','write') -and
            [string]::Equals([IO.Path]::GetDirectoryName($Path),$state.directory,[StringComparison]::OrdinalIgnoreCase) -and
            $name.StartsWith('control-',[StringComparison]::OrdinalIgnoreCase)) {
            if (!$state.qualification -or !$state.controlFiles) { throw 'Local control-file helper is unavailable' }
            if ($name -cnotmatch '\Acontrol-([1-9]|10)\.(request|reply)\z') { throw 'Control-file name is outside the frozen namespace' }
            $index=[int]$Matches[1]; $suffix=$Matches[2]
            $operation=if($Mode -ceq 'write'){'Write'}else{'Read'}
            $operation+=if($suffix -ceq 'request'){'Request'}else{'Reply'}
            return ,(Invoke-LocalControlFile $state.controlFiles $operation $index $Bytes)
        }
        $native=Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
        return ,(RunPrivateChild $native @('-NoProfile','-NonInteractive','-Command',$state.backend) $state.working $Bytes @{
            WRECKSHOP_PRIVATE_PATH=$Path;WRECKSHOP_PRIVATE_MODE=$Mode
        })
    }
    function PrivateDigest([string]$Path) {
        [byte[]]$bytes=Private $Path 'read'
        try { return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) }
        finally { [Array]::Clear($bytes,0,$bytes.Length) }
    }
    function Remember([string]$Path) {
        $digest=PrivateDigest $Path
        if ($state.files[$Path] -and $state.files[$Path] -cne $digest) { throw 'Changed private output preserved' }
        $state.files[$Path]=$digest
    }
    function AssertStopped {
        $filter="Name = 'wreckshop.exe' OR Name = 'wreckshop-worker.exe'"
        foreach ($process in @(Get-CimInstance Win32_Process -Filter $filter -OperationTimeoutSec 5 -ErrorAction Stop)) {
            if (!$process.ExecutablePath -or !$process.CommandLine) { throw 'Private cleanup process visibility unavailable' }
            $rolePrograms=@($state.program,
                (Join-Path $project '.data/build/live/server/wreckshop-worker.exe'),
                (Join-Path $project '.data/build/live/client/wreckshop.exe'))
            if ($process.ExecutablePath -iin $rolePrograms -or
                $process.ExecutablePath.StartsWith($state.scratch+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase) -or
                ($state.directory -and $process.CommandLine.Contains($state.directory,[StringComparison]::OrdinalIgnoreCase))) {
                throw 'Owned development processes still active; private state preserved'
            }
        }
    }
    function WriteOwned([string]$Path,[string]$Text) {
        if ($state.files.ContainsKey($Path)) { throw 'Duplicate private output' }
        $state.files[$Path]=$null
        $null=Private $Path 'write' ([Text.Encoding]::UTF8.GetBytes($Text))
        Remember $Path
    }
    function WriteIssueRequest([string]$Path,[string]$Text) {
        if ($state.files.ContainsKey($Path)) { throw 'Duplicate private output' }
        $state.files[$Path]=$null
        [byte[]]$bytes=Private $Path 'write-read' ([Text.Encoding]::UTF8.GetBytes($Text))
        try { $state.files[$Path]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) }
        finally { [Array]::Clear($bytes,0,$bytes.Length) }
    }
    function ExerciseIds([string]$Case) {
        switch -CaseSensitive($Case) {
            FullDisplay { return @('addon-disabled','movement-denied','grants-restored','expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control') }
            AddonDenial { return @('addon-disabled','movement-denied','position-hidden','contact-hidden','grants-restored','expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control') }
            default { throw 'Unknown reviewed D29 exercise' }
        }
    }
    function RequestedExercise {
        if(!$Context.ContainsKey('D29ControlExercise')){return 'AddonDenial'}
        if($Context.mode -cne 'Full' -or $Context.D29ControlExercise -isnot [string] -or $Context.D29ControlExercise -cnotin @('FullDisplay','AddonDenial')){throw 'Original explicit D29 exercise refused'}
        $Context.D29ControlExercise
    }
    function AssertContext {
        if (!$state.prepared -or (Ordinary $Context.sessionDirectory) -cne $state.directory -or
            (Ordinary $Context.scratchDirectory) -cne $state.scratch -or
            (Ordinary $Context.workingDirectory) -cne $state.working -or
            (Ordinary $Context.serverProgram) -cne $state.program) { throw 'Private session context changed' }
        $null=Ordinary $state.directory
    }
    switch ($Operation) {
        Prepare {
            $flag=[Environment]::GetEnvironmentVariable('WRECKSHOP_LOCAL_QUALIFICATION','Process')
            if (![string]::IsNullOrEmpty($flag) -and $flag -cne '1') { throw 'Invalid local qualification opt-in' }
            $state.qualification=$flag -ceq '1'
            $state.controls=0
            $state.d29Exercise=RequestedExercise
            if (!$IsWindows -or $state.prepared -or $state.ContainsKey('directory')) { throw 'Private preparation requires one fresh Windows session' }
            $scratch=Ordinary $Context.scratchDirectory
            $null=Under $scratch (Join-Path $project '.data/testing')
            $working=Ordinary $Context.workingDirectory
            $null=Under $working $scratch
            $program=Ordinary $Context.serverProgram
            $expectedProgram=[IO.Path]::GetFullPath((Join-Path $project '.data/build/live/server/wreckshop.exe'))
            if (![string]::Equals($program,$expectedProgram,[StringComparison]::OrdinalIgnoreCase)) { throw 'Use the pinned primary server role artifact' }
            $endpoint=$null
            if (![Net.IPEndPoint]::TryParse($Context.endpoint,[ref]$endpoint) -or !$endpoint.Port -or
                ![Net.IPAddress]::IsLoopback($endpoint.Address)) { throw 'Local development requires explicit loopback' }
            if ($Context.clock -isnot [Diagnostics.Stopwatch] -or !$Context.clock.IsRunning -or
                $Context.clock.Elapsed.TotalSeconds -ge $Context.timeoutSeconds) { throw 'Preparation deadline invalid' }
            $backendPath=Ordinary (Join-Path $project 'game/shared/networking/connection/private-files.ps1')
            if ((Get-FileHash -LiteralPath $backendPath).Hash -cne '8952215E72D8894CA64E69F8C7E926C407F92D395F48695E5A6B38664C62BF21') { throw 'DB1 private backend identity differs' }
            $state.backend=[IO.File]::ReadAllText($backendPath)
            $state.scratch=$scratch; $state.working=$working; $state.program=$program
            $label='live-'+[Guid]::NewGuid().ToString('N')
            $state.root=Join-Path $scratch ('connection-'+$label)
            $null=Private $state.root 'directory'
            foreach ($relative in @('.data','.data/tmp')) {
                $path=Join-Path $working $relative
                $null=Ordinary $path -AbsentLeaf
                if (!(Test-Path -LiteralPath $path)) { $null=New-Item -ItemType Directory -Path $path -ErrorAction Stop }
            }
            $state.directory=Join-Path $working ('.data/tmp/connect-'+$label)
            $null=Ordinary $state.directory -AbsentLeaf
            if (Test-Path -LiteralPath $state.directory) { throw 'Private session already exists' }
            $request=Join-Path $state.root 'provision.toml'
            $preparedPlayerA=1L; $preparedPlayerB=2L
            WriteOwned $request ("label = `"$label`"`nendpoint = `"$($endpoint.ToString())`"`nplayers = [$preparedPlayerA, $preparedPlayerB]`n")
            $null=RunPrivateChild $program @('--provision',$request) $working @() @{}
            foreach ($name in @('server.bin','client-0.token','client-1.token','tickets.list')) {
                $path=Join-Path $state.directory $name; $state.files[$path]=$null; Remember $path
            }
            WriteOwned (Join-Path $state.directory 'policy.toml') "movement = true`nread_x = true`ncontact = true`n"

            $qualification=if($state.qualification){'true'}else{'false'}
            WriteOwned (Join-Path $state.directory 'issuer.toml') "version = 1`nqualification = $qualification`n"
            $state.clock=$Context.clock; $state.timeoutSeconds=$Context.timeoutSeconds
            if ($state.qualification) {
                $clientPath=Ordinary (Join-Path $project 'tools/live/control-files.ps1')
                $workerPath=Ordinary (Join-Path $project 'game/shared/networking/connection/control-files.ps1')
                if ((Get-FileHash -LiteralPath $clientPath).Hash -cne '10B26FCD802712AB5BDE59F0A92CF059FBF40BCB1ECDD0A60E0322AC706FDF4A' -or
                    (Get-FileHash -LiteralPath $workerPath).Hash -cne '4C3BEAEEED4F689DD432F04447B31F11C254185069B1079173CF908BF632F496') { throw 'Local control-file helper identity differs' }
                $state.controlClientSource=[IO.File]::ReadAllText($clientPath)
                $workerSource=[IO.File]::ReadAllText($workerPath)
                . ([scriptblock]::Create($state.controlClientSource))
                $state.controlFiles=Open-LocalControlFiles $state.directory 'launcher' $state.backend $workerSource $state.working $state
            }
            if($Context.mode -ceq 'ContactDenial') {
                # Requested game values from successful preparation, never assigned native slots.
                $Context.ContactDenialPreparedGame=@{Kind='PreparedGameRequest';SourceRef=('original-game-setup:'+ [guid]::NewGuid().ToString('N'));
                    Owner=$Context;Clock=$Context.clock;RunId=$Context.runId;Run=$Context.run;Session=$Context.session;
                    PlayerA=$preparedPlayerA;PlayerB=$preparedPlayerB}
            }
            $state.prepared=$true
            return $state.directory
        }
        Issue {
            AssertContext
            if ($Player -cnotin @('A','B') -or $Ordinal -ne $state.ordinals[$Player]+1 -or $Ordinal -gt 4 -or $state.issued -ge 8) { throw 'Private issuance identity or budget refused' }
            if ($Context.clock.Elapsed.TotalSeconds -ge $Context.timeoutSeconds) { throw 'Issuance deadline exceeded' }
            $next=$state.issued+1
            $request=Join-Path $state.directory "issue-$next.request"
            $ticket=Join-Path $state.directory "issued-$next.token"
            $null=Ordinary $ticket -AbsentLeaf
            if (Test-Path -LiteralPath $ticket) { throw 'Ticket output already exists' }
            $state.files[$ticket]=$null
            $identity=if($Player -ceq 'A'){1}else{2}
            $evidenceId='issue-'+[Guid]::NewGuid().ToString('N')
            WriteIssueRequest $request ("player = $identity`nordinal = $Ordinal`nevidence_id = `"$evidenceId`"`n")
            [void](MarkIssueGap 1)
            $wait=[Diagnostics.Stopwatch]::StartNew()
            while ($wait.Elapsed.TotalSeconds -lt 10 -and $Context.clock.Elapsed.TotalSeconds -lt $Context.timeoutSeconds) {
                [void](MarkIssueGap 2)
                $ticketVisible=Test-Path -LiteralPath $ticket
                [void](MarkIssueGap 3 $(if($ticketVisible -is [bool]){[int]$ticketVisible}else{-1}))
                if ($ticketVisible) {
                    try { Remember $ticket; $state.issued=$next; $state.ordinals[$Player]=$Ordinal; $state.issuedEvidence["${Player}:$Ordinal"]=$evidenceId; return $ticket }
                    catch { $null=Ordinary $ticket }
                }
                [void](MarkIssueGap 4)
                try { Start-Sleep -Milliseconds 20 }
                finally { [void](MarkIssueGap 5) }
            }
            throw 'Fresh private ticket not completed before deadline'
        }
        PublishProtocolRefusal {
            function Integer($Value) { return (($Value -is [int]) -or ($Value -is [long])) }
            if (!$state.prepared -or $state.publishAttempted -or !$state.issuedEvidence['B:1']) { throw 'Protocol association unavailable' }
            $state.publishAttempted=$true
            $contextKeys=@('runId','sessionId','hostAuthorityPath','validationDirectory','beforeTick','remainingRunMilliseconds')
            $locatorKeys=@('schemaVersion','runId','sessionId','hostProcess','clientProcess','attempt','pid')
            if ($Context -isnot [Collections.IDictionary] -or $Locator -isnot [Collections.IDictionary] -or
                $Context.Count -ne $contextKeys.Count -or $Locator.Count -ne $locatorKeys.Count) { throw 'Invalid public protocol coordinates' }
            foreach ($key in $contextKeys) { if (!$Context.Contains($key)) { throw 'Missing public protocol coordinate' } }
            foreach ($key in $locatorKeys) { if (!$Locator.Contains($key)) { throw 'Missing public protocol locator' } }
            foreach ($key in @('sessionId','hostProcess','clientProcess','attempt','pid','schemaVersion')) {
                if (!(Integer $Locator[$key]) -or $Locator[$key] -le 0) { throw 'Invalid public protocol identity' }
            }
            if ($Locator.schemaVersion -ne 1 -or $Locator.attempt -ne 1 -or
                $Locator.hostProcess -eq $Locator.clientProcess -or !(Integer $Context.sessionId) -or
                $Context.sessionId -ne $Locator.sessionId -or $Context.runId -isnot [string] -or
                $Context.runId -cne $Locator.runId -or $Context.runId -cne (Split-Path $state.scratch -Leaf) -or
                !(Integer $Context.beforeTick) -or $Context.beforeTick -le 0 -or
                !(Integer $Context.remainingRunMilliseconds) -or $Context.remainingRunMilliseconds -le 0) { throw 'Unrelated public protocol coordinates' }
            $suffix=[IO.Path]::GetRelativePath((Join-Path $project '.data/testing'),$state.scratch)
            $validation=Ordinary (Join-Path (Join-Path $project '.data/validation') $suffix)
            $authority=Ordinary (Join-Path (Join-Path (Join-Path $project '.data/logs') $suffix) 'host.trace.jsonl.authority.jsonl')
            if ((Ordinary $Context.validationDirectory) -cne $validation -or
                (Ordinary $Context.hostAuthorityPath) -cne $authority) { throw 'Public protocol paths differ from prepared run' }
            $locatorPath=Ordinary (Join-Path $validation 'protocol-attempt.json')
            if ((Get-Item -LiteralPath $locatorPath).Length -gt 4096) { throw 'Oversized public protocol locator' }
            $observed=Get-Content -LiteralPath $locatorPath -Raw | ConvertFrom-Json -AsHashtable
            if ($observed.Count -ne $locatorKeys.Count) { throw 'Public protocol locator changed' }
            foreach ($key in $locatorKeys) { if (!$observed.ContainsKey($key) -or $observed[$key] -cne $Locator[$key]) { throw 'Public protocol locator changed' } }
            $receiptPath=Join-Path $validation 'protocol-refusal.json'
            $null=Ordinary $receiptPath -AbsentLeaf
            if (Test-Path -LiteralPath $receiptPath) { throw 'Protocol receipt already exists' }
            $budget=[Math]::Min($Context.remainingRunMilliseconds,1000*($state.timeoutSeconds-$state.clock.Elapsed.TotalSeconds))
            if ($budget -le 0) { throw 'Protocol publication deadline expired' }
            $timer=[Diagnostics.Stopwatch]::StartNew()
            $stream=[IO.File]::Open($authority,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
            $reader=[IO.StreamReader]::new($stream,[Text.UTF8Encoding]::new($false,$true))
            $buffer=[char[]]::new(4096); $pending=''; $header=$false; [long]$sequence=0; $match=$null
            try {
                while ($timer.Elapsed.TotalMilliseconds -lt $budget -and $state.clock.Elapsed.TotalSeconds -lt $state.timeoutSeconds) {
                    if ($stream.Length -gt 16MB -or $stream.Length -lt $stream.Position) { throw 'Protocol capture bounds changed' }
                    $count=$reader.Read($buffer,0,$buffer.Length)
                    if ($count) {
                        $pending += [string]::new($buffer,0,$count)
                        $lines=$pending.Split([char]10); $pending=$lines[-1]
                        if ($pending.Length -gt 65536) { throw 'Oversized public authority row' }
                        foreach ($line in $lines | Select-Object -SkipLast 1) {
                            if ($line.Length -gt 65536) { throw 'Oversized public authority row' }
                            $row=$line | ConvertFrom-Json -AsHashtable
                            if (!$header) {
                                if ($row.kind -cne 'authorityCapture' -or !(Integer $row.schemaVersion) -or $row.schemaVersion -ne 1 -or
                                    !(Integer $row.runId) -or !(Integer $row.sessionId) -or !(Integer $row.process) -or
                                    $row.runId -ne $Context.sessionId -or $row.sessionId -ne $Context.sessionId -or
                                    $row.process -ne $Locator.hostProcess) { throw 'Unrelated native authority header' }
                                $header=$true; continue
                            }
                            if (!(Integer $row.sequence) -or $row.sequence -ne $sequence+1 -or $sequence -ge 50000) { throw 'Native protocol sequence unavailable' }
                            $sequence=$row.sequence
                            if ($row.ContainsKey('tick')) {
                                if (!(Integer $row.tick) -or $row.tick -lt 0) { throw 'Invalid native observation tick' }
                                if ($row.tick -ge $Context.beforeTick) { throw 'Protocol tick deadline reached' }
                            }
                            if ($row.kind -ceq 'protocolRefused') {
                                if ($match -or $row.evidenceId -cne $state.issuedEvidence['B:1'] -or
                                    $row.reason -cne 'protocol-mismatch' -or !(Integer $row.tick) -or $row.tick -le 0 -or
                                    $row.expectedProjectSha256 -cnotmatch '\A[A-F0-9]{64}\z' -or
                                    $row.observedProjectSha256 -cnotmatch '\A[A-F0-9]{64}\z' -or
                                    $row.expectedProjectSha256 -ceq $row.observedProjectSha256 -or
                                    $row.expectedProjectSha256 -ceq ('0'*64) -or $row.observedProjectSha256 -ceq ('0'*64)) { throw 'Native refusal association unavailable' }
                                $match=$row
                            }
                        }
                    }
                    if ($match) { break }
                    if (!$count) { Start-Sleep -Milliseconds 50 }
                }
            } finally { $reader.Dispose() }
            if (!$match -or $timer.Elapsed.TotalMilliseconds -ge $budget -or $state.clock.Elapsed.TotalSeconds -ge $state.timeoutSeconds) { throw 'Observed protocol refusal unavailable before deadline' }
            $receipt=[ordered]@{
                schemaVersion=1; runId=$Locator.runId; sessionId=$Locator.sessionId
                hostProcess=$Locator.hostProcess; clientProcess=$Locator.clientProcess; attempt=$Locator.attempt
                sequence=$match.sequence; tick=$match.tick; reason='protocol-mismatch'; evidenceId=$match.evidenceId
            }
            $bytes=[Text.Encoding]::UTF8.GetBytes(($receipt | ConvertTo-Json -Compress)+"`n")
            $temporary=Join-Path $validation ('protocol-refusal.pending-'+[Guid]::NewGuid().ToString('N')+'.json')
            $output=[IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read)
            try { $output.Write($bytes,0,$bytes.Length); $output.Flush($true) } finally { $output.Dispose() }
            $null=Ordinary $receiptPath -AbsentLeaf
            [IO.File]::Move($temporary,$receiptPath,$false)
            return
        }
        Cleanup {
            function MarkCleanupStage([string]$Category) {
                try { $Context.cleanupFailureCategory=$Category } catch {}
            }
            MarkCleanupStage 'cleanup-helper-close-failed'
            # Caller must first finish all owned processes; no live cleanup.
            if ($state.controlFiles) { Close-LocalControlFiles $state.controlFiles }
            MarkCleanupStage 'cleanup-child-unresolved'
            if ($state.childUncertain) { throw 'Private child completion unresolved; state preserved' }
            if ($state.cleaned -or !$state.ContainsKey('root')) { try { [void]$Context.Remove('cleanupFailureCategory') } catch {}; return }
            MarkCleanupStage 'cleanup-process-visibility-or-liveness-refused'
            AssertStopped
            function CleanupRead([string]$Path) {
                $null=Ordinary $Path
                if (!$state.files.ContainsKey($Path) -or $state.files[$Path] -isnot [string] -or
                    $state.files[$Path] -cnotmatch '\A[A-F0-9]{64}\z') { throw 'Unverified cleanup file preserved' }
                $name=[IO.Path]::GetFileName($Path)
                if ([string]::Equals([IO.Path]::GetDirectoryName($Path),$state.directory,[StringComparison]::OrdinalIgnoreCase) -and
                    $name.StartsWith('control-',[StringComparison]::OrdinalIgnoreCase)) {
                    if ($name -cnotmatch '\Acontrol-([1-9]|10)\.(request|reply)\z' -or
                        !$state.controlFiles -or !$state.controlFiles.Closed -or
                        $state.controlFiles.Faulted -or $state.controlFiles.Uncertain -or $state.controlFiles.Pending) {
                        throw 'Control-file cleanup ownership unresolved; state preserved'
                    }
                    # Explicit terminal verification after owned helper exit and
                    # AssertStopped, through the unchanged original private guard.
                    $native=Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
                    return ,(RunPrivateChild $native @('-NoProfile','-NonInteractive','-Command',$state.backend) $state.working @() @{
                        WRECKSHOP_PRIVATE_PATH=$Path;WRECKSHOP_PRIVATE_MODE='read'
                    })
                }
                return ,(Private $Path 'read')
            }
            function CleanupDigest([string]$Path) {
                [byte[]]$bytes=CleanupRead $Path
                try { return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) }
                finally { [Array]::Clear($bytes,0,$bytes.Length) }
            }
            $timer=[Diagnostics.Stopwatch]::StartNew()
            $present=[Collections.Generic.List[string]]::new()
            MarkCleanupStage 'cleanup-original-file-verification-refused'
            foreach ($path in $state.files.Keys) {
                if ($timer.Elapsed.TotalSeconds -ge 30) { MarkCleanupStage 'cleanup-deadline-exceeded'; throw 'Private cleanup deadline exceeded; state preserved' }
                $null=Ordinary $path -AbsentLeaf
                if (!(Test-Path -LiteralPath $path)) { continue }
                if (!$state.files[$path]) { throw 'Incomplete private output preserved' }
                [byte[]]$bytes=CleanupRead $path
                try { $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) }
                finally { [Array]::Clear($bytes,0,$bytes.Length) }
                if ($digest -cne $state.files[$path]) { throw 'Changed private output preserved' }
                $present.Add($path)
            }
            MarkCleanupStage 'cleanup-directory-inventory-refused'
            foreach ($directory in @($state.directory,$state.root)) {
                if ($directory -and (Test-Path -LiteralPath $directory)) {
                    $null=Ordinary $directory
                    foreach ($item in Get-ChildItem -LiteralPath $directory -Force) {
                        if ($item.PSIsContainer -or !$state.files.ContainsKey($item.FullName)) { throw 'Unknown private content preserved' }
                    }
                }
            }
            MarkCleanupStage 'cleanup-original-recheck-or-removal-refused'
            foreach ($path in $present) {
                if ($timer.Elapsed.TotalSeconds -ge 30) { MarkCleanupStage 'cleanup-deadline-exceeded'; throw 'Private cleanup deadline exceeded; remaining state preserved' }
                # Recheck the exact bytes immediately before the DB1 unlink.
                $expected=$state.files[$path]
                if ((CleanupDigest $path) -cne $expected) { throw 'Replaced private output preserved' }
                $null=Private $path 'remove'
            }
            MarkCleanupStage 'cleanup-directory-removal-refused'
            foreach ($directory in @($state.directory,$state.root)) {
                if ($directory -and (Test-Path -LiteralPath $directory)) {
                    $null=Ordinary $directory
                    [IO.Directory]::Delete($directory,$false)
                }
            }
            $state.prepared=$false
            $state.cleaned=$true
            try { [void]$Context.Remove('cleanupFailureCategory') } catch {}
            return
        }
        Control {
            $Context.controlFailureCategory='control-precondition-failed'
            AssertContext
            if (!$state.qualification) { throw 'Local qualification is disabled; ordinary development play remains available' }
            if((RequestedExercise) -cne $state.d29Exercise){throw 'Original D29 exercise changed after preparation'}
            $ids=ExerciseIds $state.d29Exercise
            $next=$state.controls+1
            if ($next -gt $ids.Count -or $Player -cne $ids[$next-1] -or $Ordinal -le 0 -or
                $Context.clock.Elapsed.TotalSeconds -ge $Context.timeoutSeconds) { throw 'Frozen control identity or deadline refused' }
            if (!$state.evidence) {
                $state.evidence=Join-Path $state.scratch ('connection-evidence-'+[Guid]::NewGuid().ToString('N'))
                $null=Ordinary $state.evidence -AbsentLeaf
                $null=New-Item -ItemType Directory -Path $state.evidence -ErrorAction Stop
            }
            $request=Join-Path $state.directory "control-$next.request"
            $reply=Join-Path $state.directory "control-$next.reply"
            $null=Ordinary $reply -AbsentLeaf
            if (Test-Path -LiteralPath $reply) { throw 'Private control result already exists' }
            $state.files[$reply]=$null
            $Context.controlFailureCategory='control-publication-failed'
            WriteOwned $request ("control = `"$Player`"`nbefore_tick = $Ordinal`n")
            $wait=[Diagnostics.Stopwatch]::StartNew()
            $proof=$null
            $Context.controlFailureCategory='control-reply-unobserved'
            while ($wait.Elapsed.TotalSeconds -lt 10 -and $Context.clock.Elapsed.TotalSeconds -lt $Context.timeoutSeconds) {
                if (Test-Path -LiteralPath $reply) {
                    try {
                        $Context.controlFailureCategory='control-reply-read-failed'
                        [byte[]]$bytes=Private $reply 'read'
                        try { $Context.controlFailureCategory='control-reply-decode-failed'; $proof=[Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json -ErrorAction Stop }
                        finally { [Array]::Clear($bytes,0,$bytes.Length) }
                        $Context.controlFailureCategory='control-reply-retention-failed'
                        Remember $reply
                        $Context.controlFailureCategory='control-proof-validation-failed'
                        break
                    } catch { $null=Ordinary $reply }
                }
                Start-Sleep -Milliseconds 20
            }
            $fields=@('Control','Tick','EvidenceId','Status','EffectiveMask','WorkerIncarnation','ServerPid','RunId','SessionId','ProcessIdentity','Reason','Scope')
            if (!$proof -or @(Compare-Object $fields @($proof.psobject.Properties.Name) -CaseSensitive).Count -or
                $proof.Control -cne $Player -or $proof.Tick -isnot [long] -or $proof.Tick -lt 0 -or
                $proof.EvidenceId -cnotmatch '\Ahost-control-[0-9]+-[0-9]+-[0-9]+\z' -or
                $proof.ServerPid -isnot [long] -or $proof.ServerPid -le 0 -or
                $proof.RunId -isnot [long] -or $proof.RunId -le 0 -or
                $proof.SessionId -isnot [long] -or $proof.SessionId -le 0 -or
                $proof.ProcessIdentity -isnot [long] -or $proof.ProcessIdentity -le 0 -or
                ($null -ne $proof.WorkerIncarnation -and ($proof.WorkerIncarnation -isnot [long] -or $proof.WorkerIncarnation -le 0)) -or
                $proof.EffectiveMask -isnot [long] -or $proof.EffectiveMask -lt 0 -or $proof.EffectiveMask -gt 7 -or
                $proof.Scope -cnotin @('nativeHostOperation','armedHostValidatorFixture','armedOwnedWorkerLoss','recoveryReady') -or
                $proof.Status -cnotin @('applied','unavailable')) { throw 'Native control receipt is incomplete or outside its deadline' }
            $Context.controlFailureCategory='control-proof-publication-failed'
            $file=Join-Path $state.evidence "control-$next.json"
            $null=Ordinary $file -AbsentLeaf
            $encoded=[Text.Encoding]::UTF8.GetBytes(($proof | ConvertTo-Json -Depth 3 -Compress)+"`n")
            $stream=[IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read)
            try { $stream.Write($encoded,0,$encoded.Length); $stream.Flush($true) } finally { $stream.Dispose() }
            $digest=(Get-FileHash -LiteralPath $file).Hash
            $Context.controlFailureCategory='control-original-cutoff-failed'
            if ($proof.Tick -ge $Ordinal) { throw 'Native control receipt is outside its deadline; native evidence retained' }
            $Context.controlFailureCategory='control-native-unavailable'
            if ($proof.Status -cne 'applied') { throw 'Named qualification control unavailable; native evidence retained' }
            $state.controls=$next
            $null=$Context.Remove('controlFailureCategory')
            return @{Control=$proof.Control;Tick=$proof.Tick;EvidenceId=([IO.Path]::GetRelativePath($state.scratch,$file).Replace('\','/')+'@'+$digest);Scope=$proof.Scope}
        }
        default { throw 'Unknown private connection operation' }
    }
}.GetNewClosure()
@{
    Prepare={param($context)
        $null=$context.Remove('startupFailureCategory')
        try { & $invoke 'Prepare' $context }
        catch {
            if (!$context.startupFailureCategory) { $context.startupFailureCategory='preparation-check-failed' }
            throw
        }
    }.GetNewClosure()
    Issue={param($context,$player,$ordinal) & $invoke 'Issue' $context $player $ordinal}.GetNewClosure()
    PublishProtocolRefusal={param($context,$locator) & $invoke 'PublishProtocolRefusal' $context '' 0 $locator}.GetNewClosure()
    Cleanup={param($context) & $invoke 'Cleanup' $context}.GetNewClosure()
    Control={param($context,$control,$beforeTick) & $invoke 'Control' $context $control $beforeTick}.GetNewClosure()
}






