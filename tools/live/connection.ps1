#Requires -Version 7.2
# Local development only. Loading this file does not provision or start anything.
$state = @{ prepared=$false; issued=0; ordinals=@{A=0;B=0}; files=@{} }
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$invoke = {
    param([string]$Operation, $Context, [string]$Player, [long]$Ordinal)
    $ErrorActionPreference = 'Stop'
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
    function RunPrivateChild([string]$Program,[string[]]$Arguments,[string]$Working,[byte[]]$InputBytes,[hashtable]$Environment) {
        $info = [Diagnostics.ProcessStartInfo]::new()
        $info.FileName=$Program; $info.WorkingDirectory=$Working
        $info.UseShellExecute=$false; $info.CreateNoWindow=$true; $info.WindowStyle='Hidden'
        $info.RedirectStandardInput=$true; $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true
        foreach ($argument in $Arguments) { $info.ArgumentList.Add($argument) }
        foreach ($key in $Environment.Keys) { $info.Environment[$key]=$Environment[$key] }
        $process = [Diagnostics.Process]::new(); $process.StartInfo=$info
        $memory = [IO.MemoryStream]::new()
        try {
            $state.childUncertain=$true
            if (!$process.Start()) { throw 'Private child did not start' }
            $output = $process.StandardOutput.BaseStream.CopyToAsync($memory)
            $errorOutput = $process.StandardError.ReadToEndAsync()
            if ($InputBytes) { $process.StandardInput.BaseStream.Write($InputBytes,0,$InputBytes.Length) }
            $process.StandardInput.Close()
            if (!$process.WaitForExit(10000)) {
                $process.Kill($true)
                $state.childUncertain=!$process.WaitForExit(2000)
                throw 'Private operation deadline exceeded'
            }
            $state.childUncertain=$false
            $null=$output.GetAwaiter().GetResult(); $null=$errorOutput.GetAwaiter().GetResult()
            if ($process.ExitCode -ne 0 -or $memory.Length -gt 4096) { throw 'Private operation refused' }
            return ,$memory.ToArray()
        } finally { [Array]::Clear($memory.GetBuffer(),0,$memory.Capacity); $memory.Dispose(); $process.Dispose() }
    }
    function Private([string]$Path,[string]$Mode,[byte[]]$Bytes=@()) {
        $null=Ordinary $Path -AbsentLeaf:($Mode -in @('directory','write'))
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
    function AssertContext {
        if (!$state.prepared -or $Context.sessionDirectory -cne $state.directory -or
            $Context.scratchDirectory -cne $state.scratch -or $Context.workingDirectory -cne $state.working -or
            $Context.serverProgram -cne $state.program) { throw 'Private session context changed' }
        $null=Ordinary $state.directory
    }
    switch ($Operation) {
        Prepare {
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
            if ((Get-FileHash -LiteralPath $backendPath).Hash -cne '0A682714EC5853CD609F36A6F268BB8D2884E45BA712935CBF57049DC4951E2A') { throw 'DB1 private backend identity differs' }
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
            WriteOwned $request ("label = `"$label`"`nendpoint = `"$($endpoint.ToString())`"`nplayers = [1, 2]`n")
            $null=RunPrivateChild $program @('--provision',$request) $working @() @{}
            foreach ($name in @('server.bin','client-0.token','client-1.token','tickets.list')) {
                $path=Join-Path $state.directory $name; $state.files[$path]=$null; Remember $path
            }
            WriteOwned (Join-Path $state.directory 'policy.toml') "movement = true`nread_x = true`ncontact = true`n"
            $flag=[Environment]::GetEnvironmentVariable('WRECKSHOP_LOCAL_QUALIFICATION','Process')
            if ($null -ne $flag -and $flag -cne '1') { throw 'Invalid local qualification opt-in' }
            $state.qualification=$flag -ceq '1'
            $state.controls=0
            $qualification=if($state.qualification){'true'}else{'false'}
            WriteOwned (Join-Path $state.directory 'issuer.toml') "version = 1`nqualification = $qualification`n"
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
            WriteOwned $request ("player = $identity`nordinal = $Ordinal`n")
            $wait=[Diagnostics.Stopwatch]::StartNew()
            while ($wait.Elapsed.TotalSeconds -lt 10 -and $Context.clock.Elapsed.TotalSeconds -lt $Context.timeoutSeconds) {
                if (Test-Path -LiteralPath $ticket) {
                    try { Remember $ticket; $state.issued=$next; $state.ordinals[$Player]=$Ordinal; return $ticket }
                    catch { $null=Ordinary $ticket }
                }
                Start-Sleep -Milliseconds 20
            }
            throw 'Fresh private ticket not completed before deadline'
        }
        Cleanup {
            # Caller must first finish all owned processes; no live cleanup.
            if ($state.childUncertain) { throw 'Private child completion unresolved; state preserved' }
            if ($state.cleaned -or !$state.ContainsKey('root')) { return }
            AssertStopped
            $timer=[Diagnostics.Stopwatch]::StartNew()
            $present=[Collections.Generic.List[string]]::new()
            foreach ($path in $state.files.Keys) {
                if ($timer.Elapsed.TotalSeconds -ge 30) { throw 'Private cleanup deadline exceeded; state preserved' }
                $null=Ordinary $path -AbsentLeaf
                if (!(Test-Path -LiteralPath $path)) { continue }
                if (!$state.files[$path]) { throw 'Incomplete private output preserved' }
                [byte[]]$bytes=Private $path 'read'
                try { $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) }
                finally { [Array]::Clear($bytes,0,$bytes.Length) }
                if ($digest -cne $state.files[$path]) { throw 'Changed private output preserved' }
                $present.Add($path)
            }
            foreach ($directory in @($state.directory,$state.root)) {
                if ($directory -and (Test-Path -LiteralPath $directory)) {
                    $null=Ordinary $directory
                    foreach ($item in Get-ChildItem -LiteralPath $directory -Force) {
                        if ($item.PSIsContainer -or !$state.files.ContainsKey($item.FullName)) { throw 'Unknown private content preserved' }
                    }
                }
            }
            foreach ($path in $present) {
                if ($timer.Elapsed.TotalSeconds -ge 30) { throw 'Private cleanup deadline exceeded; remaining state preserved' }
                # Recheck the exact bytes immediately before the DB1 unlink.
                $expected=$state.files[$path]
                if ((PrivateDigest $path) -cne $expected) { throw 'Replaced private output preserved' }
                $null=Private $path 'remove'
            }
            foreach ($directory in @($state.directory,$state.root)) {
                if ($directory -and (Test-Path -LiteralPath $directory)) {
                    $null=Ordinary $directory
                    [IO.Directory]::Delete($directory,$false)
                }
            }
            $state.prepared=$false
            $state.cleaned=$true
            return
        }
        Control {
            AssertContext
            if (!$state.qualification) { throw 'Local qualification is disabled; ordinary development play remains available' }
            $ids=@('addon-disabled','movement-denied','position-hidden','contact-hidden','grants-restored','expired-generation','bad-second-command','bad-worker-reply','worker-interrupted','fresh-worker-control')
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
            WriteOwned $request ("control = `"$Player`"`nbefore_tick = $Ordinal`n")
            $wait=[Diagnostics.Stopwatch]::StartNew()
            $proof=$null
            while ($wait.Elapsed.TotalSeconds -lt 10 -and $Context.clock.Elapsed.TotalSeconds -lt $Context.timeoutSeconds) {
                if (Test-Path -LiteralPath $reply) {
                    try {
                        [byte[]]$bytes=Private $reply 'read'
                        try { $proof=[Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json -ErrorAction Stop }
                        finally { [Array]::Clear($bytes,0,$bytes.Length) }
                        Remember $reply
                        break
                    } catch { $null=Ordinary $reply }
                }
                Start-Sleep -Milliseconds 20
            }
            $fields=@('Control','Tick','EvidenceId','Status','EffectiveMask','WorkerIncarnation','ServerPid','RunId','SessionId','ProcessIdentity','Reason','Scope')
            if (!$proof -or @(Compare-Object $fields @($proof.psobject.Properties.Name) -CaseSensitive).Count -or
                $proof.Control -cne $Player -or $proof.Tick -isnot [long] -or $proof.Tick -lt 0 -or $proof.Tick -ge $Ordinal -or
                $proof.EvidenceId -cnotmatch '\Ahost-control-[0-9]+-[0-9]+-[0-9]+\z' -or
                $proof.ServerPid -isnot [long] -or $proof.ServerPid -le 0 -or
                $proof.RunId -isnot [long] -or $proof.RunId -le 0 -or
                $proof.SessionId -isnot [long] -or $proof.SessionId -le 0 -or
                $proof.ProcessIdentity -isnot [long] -or $proof.ProcessIdentity -le 0 -or
                ($null -ne $proof.WorkerIncarnation -and ($proof.WorkerIncarnation -isnot [long] -or $proof.WorkerIncarnation -le 0)) -or
                $proof.EffectiveMask -isnot [long] -or $proof.EffectiveMask -lt 0 -or $proof.EffectiveMask -gt 7 -or
                $proof.Scope -cnotin @('nativeHostOperation','armedHostValidatorFixture','armedOwnedWorkerLoss','recoveryReady') -or
                $proof.Status -cnotin @('applied','unavailable')) { throw 'Native control receipt is incomplete or outside its deadline' }
            $file=Join-Path $state.evidence "control-$next.json"
            $null=Ordinary $file -AbsentLeaf
            $encoded=[Text.Encoding]::UTF8.GetBytes(($proof | ConvertTo-Json -Depth 3 -Compress)+"`n")
            $stream=[IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::Read)
            try { $stream.Write($encoded,0,$encoded.Length); $stream.Flush($true) } finally { $stream.Dispose() }
            $digest=(Get-FileHash -LiteralPath $file).Hash
            if ($proof.Status -cne 'applied') { throw 'Named qualification control unavailable; native evidence retained' }
            $state.controls=$next
            return @{Control=$proof.Control;Tick=$proof.Tick;EvidenceId=([IO.Path]::GetRelativePath($state.scratch,$file).Replace('\','/')+'@'+$digest);Scope=$proof.Scope}
        }
        default { throw 'Unknown private connection operation' }
    }
}.GetNewClosure()
@{
    Prepare={param($context) & $invoke 'Prepare' $context}.GetNewClosure()
    Issue={param($context,$player,$ordinal) & $invoke 'Issue' $context $player $ordinal}.GetNewClosure()
    Cleanup={param($context) & $invoke 'Cleanup' $context}.GetNewClosure()
    Control={param($context,$control,$beforeTick) & $invoke 'Control' $context $control $beforeTick}.GetNewClosure()
}
