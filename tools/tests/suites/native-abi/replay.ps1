# A focused verdict does not rerun a worker or change the native receipt.
function Invoke-AbiEvidenceCase($Entry, [hashtable] $Options) {
    $cargo = $Entry.Id -clike 'worker-*'
    $keys = @('RunId','ReceiptSha256')
    if ($cargo) { $keys += 'WorkerLogSha256' }
    if ($Options.psbase.Count -ne $keys.Count -or @($Options.psbase.Keys | Where-Object { $_ -isnot [string] -or $_ -cnotin $keys }).Count) {
        throw "Expected inputs $($keys -join ', ') for a closed native ABI run."
    }
    $runId = $Options.RunId
    if ($runId -isnot [string] -or
        $runId -cnotmatch '\A\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d(?:_\d{2,})?(?:-([a-z0-9]+(?:-[a-z0-9]+)*))?\z' -or
        ([string]$Matches[1]).Length -gt 40) { throw 'Invalid native ABI run ID.' }
    $root = [IO.Path]::GetFullPath("$PSScriptRoot/../../../..")
    $data = Join-Path $root '.data'
    $subject = 'game/runtime/addon-worker/abi'
    $matrix = Get-RunPaths $subject
    $bytes = [IO.File]::ReadAllBytes("$($matrix.validation)/result.json")
    if ($Options.ReceiptSha256 -isnot [string] -or
        $Options.ReceiptSha256 -cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))) {
        throw 'Native ABI receipt differs from the supplied digest.'
    }
    $parent = [Text.UTF8Encoding]::new($false, $true).GetString($bytes) | ConvertFrom-Json -AsHashtable -NoEnumerate
    if ($parent -isnot [Collections.IDictionary] -or $parent.subject -cne $subject -or
        $parent.run -cne $runId -or $parent.command[1] -cne 'abi' -or $parent.result -cne 'pass' -or
        $parent.exitCode -isnot [long] -or $parent.exitCode -ne 0 -or
        $parent.finishedAt -isnot [datetime] -or $parent.finishedAt.ToUniversalTime() -gt [datetime]::UtcNow -or
        $parent.source.commit -cne (git -C $root rev-parse HEAD) -or $LASTEXITCODE -ne 0 -or
        $parent.source.diffSha256 -cne (Get-DiffIdentity $root) -or
        (Get-ResultState $root $parent.inputs @(Get-AbiInputs)) -cne 'current') {
        throw 'Require a completed native ABI receipt on the original revision and unchanged inputs.'
    }
    $inventory = Get-Inventory
    if ($cargo) {
        if ($parent.workerLogSha256 -isnot [string] -or $Options.WorkerLogSha256 -isnot [string] -or
            $Options.WorkerLogSha256 -cne $parent.workerLogSha256) {
            throw 'The worker log digest differs from the original ABI receipt.'
        }
        $lines = @(Read-GuestWorkerLog 'worker' "$($matrix.logs)/test.log" $parent.workerLogSha256)
        $state = New-AbiRunState $inventory @() $lines @{ exitCode = $parent.exitCode }
        $problems = @(& $Entry.File $state)
    } else {
        $state = New-AbiRunState $inventory $parent.guests @() @{}
        $targets = (Import-PowerShellDataFile -LiteralPath "$root/tools/addons/catalog.psd1").Targets
        $worker = $parent.build.artifacts['wreckshop-worker']
        if ($worker -isnot [string] -or $worker -cnotmatch '\A[A-F0-9]{64}\z') { throw 'Missing original ABI worker identity.' }
        # Never use receipt-supplied paths to choose which child or log to open.
        $guests = @{}
        foreach ($package in $state.Packages) {
            $match = @($state.Ran | Where-Object addon -ceq $package.Id)
            $target = @($targets | Where-Object Id -ceq $package.Language)
            if ($match.Count -ne 1 -or $target.Count -ne 1) { throw "Missing or ambiguous ABI evidence for $($package.Id)." }
            $paths = Get-RunPaths $package.Path
            $path = "$($paths.validation)/result.json"
            $relative = Get-RunRelativePath $matrix.validation $path
            $childBytes = [IO.File]::ReadAllBytes($path)
            if ($match[0].receiptSha256 -isnot [string] -or
                $match[0].receiptSha256 -cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($childBytes)) -or
                $match[0].entered -isnot [bool] -or !$match[0].entered) {
                throw "Unbound ABI child receipt or start for $($package.Id)."
            }
            $result = [Text.UTF8Encoding]::new($false,$true).GetString($childBytes) | ConvertFrom-Json -NoEnumerate
            Assert-AbiChild $parent $package $target[0] $match[0] $result $paths $relative $worker
            if ($result.result -cne 'pass' -or $result.finishedAt -gt $parent.finishedAt -or
                $result.testLogSha256 -cne $match[0].testLogSha256 -or $result.workerSha256 -cne $match[0].workerSha256 -or
                $result.moduleSha256 -cne $match[0].moduleSha256 -or $result.artifactSha256 -cne $match[0].artifactSha256) {
                throw "Unmatched native ABI child receipt for $($package.Id)."
            }
            $lines = @(Read-GuestWorkerLog $package.Id "$($paths.logs)/test.log" $result.testLogSha256)
            $guests[$package.Id] = New-AbiGuestState $package.Id $state.Wire $lines
        }
        if (!$guests.Count -or $guests.Count -ne $parent.guests.Count) { throw 'Incomplete native ABI guest set.' }
        $problems = @(if ($Entry.Id -ceq 'guest-inventory') {
            & $Entry.File $state
        } else {
            foreach ($package in $state.Packages) { & $Entry.File $guests[$package.Id] }
        })
    }
    if ($problems.Count) { throw ($problems -join [Environment]::NewLine) }
}
