# Loaded by tools/xmake.ps1 before any tool bootstrap.
function Assert-SlotName([string]$Name) {
    if ($Name -cnotmatch '\A[a-z][a-z0-9-]{0,23}\z') { throw 'Invalid slot or job key' }
}
function Assert-SlotOrdinary([string]$Path,[switch]$File) {
    $full = [IO.Path]::GetFullPath($Path)
    $parent = [IO.Path]::GetDirectoryName($full)
    if ($parent) { Assert-SlotOrdinary $parent }
    $item = Get-Item -LiteralPath $full -Force -ErrorAction Stop
    if ($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ($File -and $item -isnot [IO.FileInfo]) -or (!$File -and !$item.PSIsContainer)) {
        throw "Linked or unexpected validation item: $full"
    }
}
function Write-SlotRecord([string]$Path,$Record) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Record | ConvertTo-Json -Depth 5))
    $temp = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    $stream = [IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
    [IO.File]::Move($temp,$Path,$false)
}
function Read-SlotRecord([string]$Path) {
    Assert-SlotOrdinary $Path -File
    Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
}
function Get-SlotLifecycleRoot([string]$OwnerRoot) {
    $parent = Join-Path $OwnerRoot '.data/tmp'
    Assert-SlotOrdinary $parent
    $ledger = Join-Path $parent 'validation-lifecycle'
    [void][IO.Directory]::CreateDirectory($ledger)
    Assert-SlotOrdinary $ledger
    $ledger
}
function Open-SlotLock([string]$Path) {
    if (Test-Path -LiteralPath $Path) { Assert-SlotOrdinary $Path -File }
    [IO.File]::Open($Path,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
}
function Open-SlotAdmission([string]$Ledger) {
    $limit=[Diagnostics.Stopwatch]::StartNew()
    do {
        try { return Open-SlotLock (Join-Path $Ledger 'admission.lock') }
        catch [IO.IOException] { Start-Sleep -Milliseconds 50 }
    } while ($limit.ElapsedMilliseconds -lt 3000)
    throw 'Slot admission ledger was busy for 3 seconds'
}
function Get-SlotFree([string]$Path) {
    [IO.DriveInfo]::new([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Path))).AvailableFreeSpace
}
function Assert-SlotCapacity([long]$Free,[long]$Peak,[long]$Floor,[long]$Reserved) {
    if ($Peak -le 0 -or $Floor -lt 0 -or $Reserved -lt 0 -or
        [decimal]$Free -lt ([decimal]$Peak + $Floor + $Reserved)) { throw 'Insufficient disk for peak, floor and outstanding reservations' }
}
function Read-SlotTickets([string]$Ledger) {
    foreach ($item in Get-ChildItem -LiteralPath $Ledger -Filter '*.ticket.json' -File -Force) {
        $ticket = Read-SlotRecord $item.FullName
        Assert-SlotName $ticket.slot
        Assert-SlotName $ticket.job
        if ($item.Name -cne "$($ticket.slot).ticket.json" -or $ticket.peak -le 0 -or $ticket.floor -lt 0) { throw 'Malformed slot ticket' }
        $closed = Join-Path $Ledger "$($ticket.slot).finished.json"
        if (Test-Path -LiteralPath $closed) {
            $record = Read-SlotRecord $closed
            if ($record.slot -cne $ticket.slot -or $record.job -cne $ticket.job -or $record.status -cne 'finished') {
                throw 'Malformed slot finish record'
            }
        } else { $ticket }
    }
}
function Get-SlotBudget([object[]]$Others,[long]$Floor) {
    $reserve = 0L
    foreach ($other in $Others) {
        $reserve = [long]([decimal]$reserve + [long]$other.peak)
        $Floor = [Math]::Max($Floor,[long]$other.floor)
    }
    @{reserve=$reserve;floor=$Floor}
}
function Register-SlotLifecycle([string]$OwnerRoot,[string]$Slot,[string]$Job,[long]$Peak,[long]$Floor,[string]$Phase,[string]$ScopeSha) {
    Assert-SlotName $Slot
    Assert-SlotName $Job
    $ledger = Get-SlotLifecycleRoot $OwnerRoot
    # A directory walk can outlast another job's admission timeout.
    # Refresh observations under admission. Only unreserved outputs with no
    # other writer through ticket publication may be scanned this way.
    $observed = @{}
    $snapshot = @(Read-SlotTickets $ledger)
    $unknown = @(Get-EngineBuildInventory $OwnerRoot $ledger $snapshot $observed | Where-Object state -CEQ unresolved)
    if ($unknown.Count) {
        $detail = @($unknown | ForEach-Object { "$($_.root): $($_.reason)" }) -join '; '
        throw "Unresolved engine build locations: $detail"
    }
    $lock = Open-SlotAdmission $ledger
    try {
        # Re-read under lock so a concurrent allocation cannot spend the
        # same disk budget or register the same job during the walk.
        $others = @(Read-SlotTickets $ledger)
        if ($others.job -ccontains $Job) { throw 'Resolve the previous slot for this job before another allocation' }
        # Include newly unreserved roots and changes within existing ones.
        $stale = @(Get-EngineBuildInventory $OwnerRoot $ledger $others $observed -Recheck | Where-Object state -CEQ unresolved)
        if ($stale.Count) { throw "Unresolved engine build locations before admission: $($stale.root -join ', ')" }
        $budget = Get-SlotBudget $others $Floor
        Assert-SlotCapacity (Get-SlotFree $ledger) $Peak $budget.floor $budget.reserve
        $ticket=@{slot=$Slot;job=$Job;peak=$Peak;floor=$Floor;phase=$Phase;scopeSha=$ScopeSha}
        $null=Get-ApprovedSlotScope $ledger ([pscustomobject]$ticket)
        Write-SlotRecord (Join-Path $ledger "$Slot.ticket.json") $ticket
    } finally { $lock.Dispose() }
}
function Enter-SlotCommand([string]$OwnerRoot,[string]$Slot) {
    Assert-SlotName $Slot
    $ledger = Get-SlotLifecycleRoot $OwnerRoot
    $lock = Open-SlotLock (Join-Path $ledger "$Slot.lock")
    try {
        $ticket = Read-SlotRecord (Join-Path $ledger "$Slot.ticket.json")
        $admission = Open-SlotAdmission $ledger
        try {
            if ((Test-Path -LiteralPath (Join-Path $ledger "$Slot.running.json")) -or
                (Test-Path -LiteralPath (Join-Path $ledger "$Slot-terminal.json")) -or
                (Test-Path -LiteralPath (Join-Path $ledger "$Slot.pending.json")) -or
                (Test-Path -LiteralPath (Join-Path $ledger "$Slot.finished.json"))) { throw 'Slot teardown started or finished' }
            $budget = Get-SlotBudget @(Read-SlotTickets $ledger | Where-Object slot -CNE $Slot) $ticket.floor
            Assert-SlotCapacity (Get-SlotFree $ledger) $ticket.peak $budget.floor $budget.reserve
        } finally { $admission.Dispose() }
        $lock
    } catch { $lock.Dispose(); throw }
}
# Keep the normal filename rules everywhere except the pinned Xmake
# Visual Studio templates. Richer template names are literal leaf names.
function Test-SlotPlanFileName($Relative, [string]$XmakeDirectory) {
    if ($Relative -isnot [string]) { return $false }
    if ($Relative -cmatch '\A(?:build|tools|cache)/[a-zA-Z0-9_.+@/-]+\z') { return $true }
    $root = '\Atools/(?<package>xmake/[0-9]+\.[0-9]+\.[0-9]+)/xmake/scripts/vsxmake/vsproj/templates/'
    $group = '(?<group>csproj|sln|vcxproj(?:\.filters)?)/'
    $leaf = '(?<name>#target#\.(?:csproj|vcxproj(?:\.filters)?)|[A-Za-z][A-Za-z0-9.]*\([a-z_]+(?:,[a-z_]+)*\))\z'
    if ($Relative -cnotmatch ($root + $group + $leaf)) { return $false }
    if ($Matches.name.StartsWith('#') -and $Matches.name -cne "#target#.$($Matches.group)") { return $false }
    return $Matches.package -ceq $XmakeDirectory
}
function Complete-SlotLifecycle([string]$OwnerRoot,[string]$Slot,[string]$PlanSha) {
    Assert-SlotName $Slot
    if ($PlanSha -cnotmatch '\A[0-9A-F]{64}\z') { throw 'Expected the independently released plan digest' }
    $ledger = Get-SlotLifecycleRoot $OwnerRoot
    $lock = Open-SlotLock (Join-Path $ledger "$Slot.lock")
    try {
        $ticket = Read-SlotRecord (Join-Path $ledger "$Slot.ticket.json")
        $scope = Get-ApprovedSlotScope $ledger $ticket
        if ($scope.mode -cne 'apply') { throw 'Destructive teardown is disabled' }
        $finished = Join-Path $ledger "$Slot.finished.json"
        if (Test-Path -LiteralPath $finished) { throw 'Slot already finished' }
        $base = [IO.Path]::GetFullPath((Join-Path $OwnerRoot ".data/tmp/validation-$Slot"))
        $registration = Read-SlotRecord (Join-Path $base '.validation-slot.json')
        $ownerBytes = [Text.Encoding]::UTF8.GetBytes([IO.Path]::GetFullPath($OwnerRoot).ToUpperInvariant())
        $ownerHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($ownerBytes))
        if ($ticket.slot -cne $Slot -or $registration.schema -ne 1 -or $registration.slot -cne $Slot -or
            $registration.ownerRootSha256 -cne $ownerHash -or
            $registration.phase -cnotin @('empty','cache-only','missing-archive')) { throw 'Wrong W12 slot registration' }
        $planFile = Join-Path $ledger "$Slot.plan.json"
        Assert-SlotOrdinary $planFile -File
        $bytes = [IO.File]::ReadAllBytes($planFile)
        if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $PlanSha) { throw 'Plan digest differs' }
        $plan = [Text.UTF8Encoding]::new($false,$true).GetString($bytes) | ConvertFrom-Json
        if ($plan.PSObject.Properties['scopeSha'] -or $plan.PSObject.Properties['terminalSha'] -or
            $plan.PSObject.Properties['ownerRootSha256']) {
            throw 'Native teardown plans require completion through the native validation lifecycle'
        }
        if ($plan.slot -cne $Slot -or $plan.job -cne $ticket.job -or $plan.phase -cne $registration.phase -or
            $plan.outcome -cnotin @('passed','failed','interrupted') -or $plan.diagnostics -cnotmatch '\A[a-z0-9-]{1,40}\.json\z') {
            throw 'Require exact last-consumer and retained-diagnostics plan'
        }
        $receipt = Read-SlotRecord (Join-Path $ledger $plan.diagnostics)
        if ($receipt.slot -cne $Slot -or $receipt.job -cne $ticket.job -or $receipt.outcome -cne $plan.outcome -or
            $receipt.lastConsumerExited -isnot [bool] -or !$receipt.lastConsumerExited) { throw 'Last consumer or diagnostics unresolved' }
        $pending = Join-Path $ledger "$Slot.pending.json"
        $resume = Test-Path -LiteralPath $pending
        if ($resume) {
            $prior = Read-SlotRecord $pending
            if ($prior.planSha -cne $PlanSha) { throw 'Interrupted teardown requires its exact approved plan' }
        }
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $xmakeDirectory = $null
        if ($plan.files.path -clike 'tools/xmake/*/xmake/scripts/vsxmake/vsproj/templates/*') {
            $xmakeDirectory = (Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/packages.psd1").xmake.Directory
        }
        $todo = foreach ($row in $plan.files) {
            if (!(Test-SlotPlanFileName $row.path $xmakeDirectory) -or
                ($row.path -split '/' | Where-Object { $_ -eq '' -or $_ -match '[. ]$' -or $_ -match '^(?:con|prn|aux|nul|com[0-9]|lpt[0-9])(?:\.|$)' }) -or
                !@($scope.roots | Where-Object { $row.path.StartsWith("$_/",[StringComparison]::OrdinalIgnoreCase) }).Count -or
                @($scope.retain | Where-Object { $_ -and ($row.path -ieq $_ -or $row.path.StartsWith("$_/",[StringComparison]::OrdinalIgnoreCase)) }).Count -or
                !$seen.Add($row.path) -or $row.sha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $row.bytes -lt 0) {
                throw 'Unsafe or duplicate cleanup row'
            }
            $path = [IO.Path]::GetFullPath((Join-Path $base $row.path))
            if (!$path.StartsWith("$base\",[StringComparison]::OrdinalIgnoreCase)) { throw 'Cleanup path escapes slot' }
            Assert-SlotOrdinary (Split-Path -Parent $path)
            if (!(Test-Path -LiteralPath $path)) {
                if ($resume) { continue }
                throw "Missing cleanup input: $($row.path)"
            }
            Assert-SlotOrdinary $path -File
            if ((Get-Item -LiteralPath $path).Length -ne $row.bytes -or (Get-FileHash -LiteralPath $path).Hash -cne $row.sha256) {
                throw "Cleanup input changed: $($row.path)"
            }
            [pscustomobject]@{path=$path;relative=$row.path;bytes=$row.bytes;sha=$row.sha256}
        }
        $freeBefore = Get-SlotFree $base
        if (!$resume) { Write-SlotRecord $pending @{planSha=$PlanSha;freeBefore=$freeBefore} }
        $removed = 0L
        foreach ($row in $todo) {
            Assert-SlotOrdinary $row.path -File
            if ((Get-Item -LiteralPath $row.path).Length -ne $row.bytes -or (Get-FileHash -LiteralPath $row.path).Hash -cne $row.sha) {
                throw "Cleanup input changed: $($row.relative)"
            }
            [IO.File]::Delete($row.path)
            if (Test-Path -LiteralPath $row.path) { throw "Cleanup input remains: $($row.relative)" }
            $removed += $row.bytes
        }
        $freeAfter = Get-SlotFree $base
        $leftovers=@(Get-SlotInventory $base $scope)
        $keptBytes=0L
        foreach ($entry in $leftovers) { if ($entry.kind -ceq 'owned-file') { $keptBytes += $entry.bytes } }
        $result = @{slot=$Slot;job=$ticket.job;status='finished';planSha=$PlanSha;outcome=$plan.outcome;
            verifiedLeftoverFiles=@($leftovers | Where-Object kind -CEQ owned-file).Count;verifiedLeftoverBytes=$keptBytes;
            logicalBytesThisAttempt=$removed;freeBefore=$freeBefore;freeAfter=$freeAfter;volumeDelta=$freeAfter-$freeBefore}
        if ($leftovers.Count) {
            $result.status='retained-hold'
            $result.exceptions=@($leftovers | Select-Object relative,kind,bytes)
            $exceptions=Join-Path $ledger "$Slot.exceptions.$([guid]::NewGuid().ToString('N')).json"
            Write-SlotRecord $exceptions $result
            throw "Retained or unresolved boundaries remain. Reservation held. Evidence: $exceptions"
        }
        Write-SlotRecord $finished $result
        [pscustomobject]$result
    } finally { $lock.Dispose() }
}

# Read entry names along the approved routes. Excluded and unknown boundaries are never entered.
function Get-SlotInventory([string]$Base,$Scope) {
    Assert-SlotOrdinary $Base
    function Visit-SlotEntry($Item,[string]$Relative) {
        $retained = @($Scope.retain | Where-Object { $_ -and ($Relative -ieq $_ -or $Relative.StartsWith("$_/",[StringComparison]::OrdinalIgnoreCase)) }).Count
        $owned = @($Scope.roots | Where-Object { $Relative -ieq $_ -or $Relative.StartsWith("$_/",[StringComparison]::OrdinalIgnoreCase) }).Count
        $route = @($Scope.roots | Where-Object { $_.StartsWith("$Relative/",[StringComparison]::OrdinalIgnoreCase) }).Count
        $kind = if ($retained) { 'retained-boundary' }
            elseif (!$owned -and !$route) { 'unowned-boundary' }
            elseif ($Item.LinkType -or ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { 'linked-boundary' }
            elseif ($Item.PSIsContainer) {
                foreach ($child in Get-ChildItem -LiteralPath $Item.FullName -Force) {
                    Visit-SlotEntry $child "$Relative/$($child.Name)"
                }
                return
            } elseif ($owned -and $Relative -match '/' -and $Scope.roots -inotcontains $Relative) { 'owned-file' }
            else { 'unexpected-boundary' }
        $size = if ($kind -ceq 'owned-file') { $Item.Length }
        [pscustomobject]@{ relative=$Relative;kind=$kind;bytes=$size;fullName=$Item.FullName }
    }
    foreach ($name in 'build','tools','cache') {
        try { $entry = Get-Item -LiteralPath (Join-Path $Base $name) -Force -ErrorAction Stop }
        catch [System.Management.Automation.ItemNotFoundException] { continue }
        Visit-SlotEntry $entry $name
    }
}
function Get-ApprovedSlotScope([string]$Ledger,$Ticket) {
    $file=Join-Path $Ledger "$($Ticket.slot).scope.json"
    Assert-SlotOrdinary $file -File
    $bytes=[IO.File]::ReadAllBytes($file)
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $Ticket.scopeSha) { throw 'Unapproved cleanup scope' }
    $scope=[Text.UTF8Encoding]::new($false,$true).GetString($bytes) | ConvertFrom-Json
    if ($scope.PSObject.Properties['requirePlanApproval'] -or $scope.PSObject.Properties['slotTools'] -or
        $scope.PSObject.Properties['privateHelper']) {
        throw 'This reviewed scope requires the native validation lifecycle'
    }
    if ($scope.job -cne $Ticket.job -or $scope.slot -cne $Ticket.slot -or $scope.phase -cne $Ticket.phase -or
        $scope.mode -cnotin @('preview','apply')) { throw 'Wrong scope owner, phase or mode' }
    $paths=@($scope.roots)+@($scope.retain | Where-Object { $_ })
    foreach ($path in $paths) {
        if ($path -cnotmatch '\A(?:build|cache|tools)(?:/[A-Za-z0-9_.+-]+)*\z' -or
            ($path -split '/' | Where-Object { $_ -match '[.]$|^(?:con|prn|aux|nul|com[0-9]|lpt[0-9])(?:\.|$)' })) {
            throw "Unowned cleanup scope: $path"
        }
    }
    if (!$scope.roots.Count) { throw 'Missing owned roots' }
    $scope
}
function Invoke-SlotFinish([string]$OwnerRoot,[string]$Slot) {
    $ledger=Get-SlotLifecycleRoot $OwnerRoot
    $lock=Open-SlotLock (Join-Path $ledger "$Slot.lock")
    try {
        $ticket=Read-SlotRecord (Join-Path $ledger "$Slot.ticket.json")
        $scope=Get-ApprovedSlotScope $ledger $ticket
        $terminal=Read-SlotRecord (Join-Path $ledger "$Slot-terminal.json")
        $base=Join-Path $OwnerRoot ".data/tmp/validation-$Slot"
        $planFile=Join-Path $ledger "$Slot.plan.json"
        if (Test-Path -LiteralPath (Join-Path $ledger "$Slot.pending.json")) {
            throw 'Interrupted teardown requires the independently released plan digest'
        }
        $fresh = !(Test-Path -LiteralPath $planFile)
        if ($fresh) {
            $rows=@(foreach ($file in Get-SlotInventory $base $scope | Where-Object kind -CEQ owned-file) {
                @{path=$file.relative;bytes=$file.bytes;sha256=(Get-FileHash -LiteralPath $file.fullName).Hash}
            })
            $proposed = @{slot=$Slot;job=$ticket.job;phase=$ticket.phase;outcome=$terminal.outcome;diagnostics="$Slot-terminal.json";files=$rows}
            $expected = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
                [Text.Encoding]::UTF8.GetBytes(($proposed | ConvertTo-Json -Depth 5))))
            Write-SlotRecord $planFile $proposed
        }
        Assert-SlotOrdinary $planFile -File
        $digest=(Get-FileHash -LiteralPath $planFile).Hash
        if ($scope.mode -eq 'preview') {
            Write-Host "Teardown held in preview: $Slot plan $digest"
            return
        }
        if (!$fresh -or $digest -cne $expected) {
            throw 'Existing or changed plan requires an independently released digest'
        }
    } finally { $lock.Dispose() }
    Complete-SlotLifecycle $OwnerRoot $Slot $digest
}
function Invoke-SlotConsumer([string]$OwnerRoot,[string]$Slot,[string]$Job,[scriptblock]$Command,[switch]$Last) {
    $ledger=Get-SlotLifecycleRoot $OwnerRoot
    $lock=Enter-SlotCommand $OwnerRoot $Slot
    $failure=$null
    $exitCode=0
    try {
        $ticket=Read-SlotRecord (Join-Path $ledger "$Slot.ticket.json")
        if ($ticket.job -cne $Job) { throw 'Caller did not inherit the active job key' }
        $null=Get-ApprovedSlotScope $ledger $ticket
        $logName="$Slot-step-$([guid]::NewGuid().ToString('N')).log"
        $log=Join-Path $ledger $logName
        $running=Join-Path $ledger "$Slot.running.json"
        Write-SlotRecord $running @{slot=$Slot;job=$Job;log=$logName}
        $stream=[IO.File]::Open($log,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        $logWriter=[IO.StreamWriter]::new($stream)
        try {
            $global:LASTEXITCODE=0
            try {
                & $Command *>&1 | ForEach-Object { $logWriter.WriteLine("$_"); Write-Host "$_" }
                # Match the scope reset above. A caller can have a stale local LASTEXITCODE.
                $exitCode=$global:LASTEXITCODE
                if ($exitCode -isnot [int]) { throw 'Validation consumer returned no native status.' }
            } catch {
                $failure=$_
                $exitCode=if ($global:LASTEXITCODE -is [int] -and $global:LASTEXITCODE) { $global:LASTEXITCODE } else { 1 }
                $logWriter.WriteLine("$_")
            }
        } finally { $logWriter.Dispose() }
        if ($Last -or $exitCode) {
            $outcome=if ($exitCode) { 'failed' } else { 'passed' }
            Write-SlotRecord (Join-Path $ledger "$Slot-terminal.json") @{
                slot=$Slot;job=$Job;outcome=$outcome;exit=$exitCode;lastConsumerExited=$true
                log=$logName;logSha=(Get-FileHash -LiteralPath $log).Hash
            }
        }
        [IO.File]::Delete($running)
    } finally { $lock.Dispose() }
    if ($Last -or $exitCode) {
        try { Invoke-SlotFinish $OwnerRoot $Slot | Out-Host }
        catch { if (!$exitCode) { throw }; Write-Warning "Teardown remains pending: $_" }
        if ($failure) { throw $failure }
        if ($exitCode) { throw "Final consumer exited $exitCode" }
    }
}
function Repair-SlotLifecycle([string]$OwnerRoot,[string]$Slot,[string]$ScopeSha) {
    $ledger=Get-SlotLifecycleRoot $OwnerRoot
    Assert-SlotName $Slot
    $lock=Open-SlotLock (Join-Path $ledger "$Slot.lock")
    try {
        $ticket=Read-SlotRecord (Join-Path $ledger "$Slot.ticket.json")
        if ($ScopeSha -cne $ticket.scopeSha) { throw 'Recovery requires the released scope SHA' }
        $scope=Get-ApprovedSlotScope $ledger $ticket
        if (Test-Path -LiteralPath (Join-Path $ledger "$Slot.finished.json")) { throw 'Slot already finished' }
        $base=Join-Path $OwnerRoot ".data/tmp/validation-$Slot"
        if (!(Test-Path -LiteralPath "$base/.validation-slot.json")) {
            if (Test-Path -LiteralPath $base) {
                Assert-SlotOrdinary $base
                if (Get-ChildItem -LiteralPath $base -Force) { throw 'Unregistered slot has contents; preserve it' }
            }
            if ($scope.mode -cne 'apply') { throw 'Registration recovery held in preview' }
            foreach ($suffix in @('.pending.json','.plan.json','-terminal.json','.running.json')) {
                if (Test-Path -LiteralPath (Join-Path $ledger "$Slot$suffix")) { throw 'Unregistered teardown remains unresolved' }
            }
            Write-SlotRecord (Join-Path $ledger "$Slot.finished.json") @{slot=$Slot;job=$ticket.job;status='finished';outcome='unregistered';logicalBytesThisAttempt=0}
            return
        }
        $terminal=Join-Path $ledger "$Slot-terminal.json"
        if (!(Test-Path -LiteralPath $terminal)) {
            $running=Join-Path $ledger "$Slot.running.json"
            $logName=$null
            if (Test-Path -LiteralPath $running) {
                $step=Read-SlotRecord $running
                if ($step.slot -cne $Slot -or $step.job -cne $ticket.job -or
                    $step.log -cnotmatch ('\A'+[regex]::Escape($Slot)+'-step-[a-f0-9]{32}\.log\z')) { throw 'Wrong interrupted step record' }
                $logName=$step.log
            }
            $logSha=if ($logName) {
                $log=Join-Path $ledger $logName
                if (Test-Path -LiteralPath $log) { Assert-SlotOrdinary $log -File; (Get-FileHash -LiteralPath $log).Hash }
            }
            Write-SlotRecord $terminal @{slot=$Slot;job=$ticket.job;outcome='interrupted';exit=$null;lastConsumerExited=$true;log=$logName;logSha=$logSha}
        }
    } finally { $lock.Dispose() }
    Invoke-SlotFinish $OwnerRoot $Slot
}

function Get-EngineBuildLocation([string]$OwnerRoot,[string]$Relative,[hashtable]$Observed,[switch]$Recheck) {
    $path=$OwnerRoot
    foreach ($component in $Relative.Split('/')) {
        $path=Join-Path $path $component
        try { $entry=Get-Item -LiteralPath $path -Force -ErrorAction Stop }
        catch [System.Management.Automation.ItemNotFoundException] {
            if ($Recheck -and $Observed.ContainsKey($Relative)) {
                return [pscustomobject]@{root=$Relative;state='unresolved';reason='build root disappeared'}
            }
            return
        }
        if (!$entry.PSIsContainer -or $entry.LinkType -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            return [pscustomobject]@{root=$Relative;state='unresolved';reason='linked or non-directory component'}
        }
    }
    if ($Recheck) {
        if (!$Observed.ContainsKey($Relative)) {
            return [pscustomobject]@{root=$Relative;state='unresolved';reason='new or released build root'}
        }
        # Recheck parents first. A changed directory can contain an entry
        # absent from the walk. A new hard link need not change its parent.
        foreach ($node in $Observed[$Relative]) {
            $created=$node.CreationTimeUtc
            $written=$node.LastWriteTimeUtc
            $attributes=$node.Attributes
            $node.Refresh()
            if (!$node.Exists -or $node.Attributes -ne $attributes -or
                $node.CreationTimeUtc -ne $created -or $node.LastWriteTimeUtc -ne $written -or
                ($node -is [IO.FileInfo] -and $node.LinkType)) {
                return [pscustomobject]@{root=$Relative;state='unresolved';reason="changed item $($node.Name)"}
            }
        }
        return
    }
    # Retained payload is provisional until all siblings and descendants
    # have been screened. Never descend through a link or top-level xmake.
    $pending=[Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $pending.Push($entry)
    if ($null -ne $Observed) {
        $nodes=[Collections.Generic.List[IO.FileSystemInfo]]::new()
        $nodes.Add($entry)
        $Observed[$Relative]=$nodes
    }
    $retained=$false
    while ($pending.Count) {
        $parent=$pending.Pop()
        foreach ($item in $parent.EnumerateFileSystemInfos()) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                return [pscustomobject]@{root=$Relative;state='unresolved';reason="linked item $($item.Name)"}
            }
            if ($item -is [IO.DirectoryInfo] -and $parent.FullName -ceq $entry.FullName -and $item.Name -ceq 'xmake') { continue }
            if ($null -ne $Observed) { $nodes.Add($item) }
            if ($item -is [IO.FileInfo]) {
                $item.Refresh()
                if (!$item.Exists -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                    return [pscustomobject]@{root=$Relative;state='unresolved';reason="linked or changed item $($item.Name)"}
                }
                $retained=$true
            } else {
                $pending.Push($item)
            }
        }
    }
    if ($retained) { return [pscustomobject]@{root=$Relative;state='retained';reason='build data exists'} }
}
function Get-EngineBuildInventory([string]$OwnerRoot,[string]$Ledger,[object[]]$Tickets,[hashtable]$Observed,[switch]$Recheck) {
    $tmp=Join-Path $OwnerRoot '.data/tmp'
    Assert-SlotOrdinary $tmp
    $locations=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    [void]$seen.Add('.data/build')
    [pscustomobject]@{root='.data/build';state='primary';reason='shared engine output'}
    foreach ($ticket in $Tickets) {
        $output=".data/tmp/validation-$($ticket.slot)/build"
        if ($seen.Add($output)) {
            [pscustomobject]@{root=$output;state='reserved';reason=$ticket.job}
        }
    }
    foreach ($legacy in 'bf0','llvm') { [void]$locations.Add(".data/tmp/$legacy/.data/build") }
    foreach ($item in Get-ChildItem -LiteralPath $tmp -Filter 'validation-*' -Force) {
        if ($item.Name -ine 'validation-lifecycle') { [void]$locations.Add(".data/tmp/$($item.Name)/build") }
    }
    $declared=Join-Path $Ledger 'engine-output-roots.json'
    if (Test-Path -LiteralPath $declared) {
        $record=Read-SlotRecord $declared
        foreach ($output in $record.roots) {
            if ($output -isnot [string] -or
                $output -cnotmatch '\A\.data/tmp/[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}/(?:\.data/)?build\z' -or
                $output -match '\A\.data/tmp/validation-lifecycle/') { throw "Unresolved declared engine location: $output" }
            [void]$locations.Add($output)
        }
    }
    foreach ($output in $locations) {
        if ($seen.Add($output)) {
            if ($output -cnotmatch '\A\.data/tmp/[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}/(?:\.data/)?build\z') {
                [pscustomobject]@{root=$output;state='unresolved';reason='unexpected validation directory name'}
                continue
            }
            Get-EngineBuildLocation $OwnerRoot $output $Observed -Recheck:$Recheck
        }
    }
}
