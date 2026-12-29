function Read-GuestWorkerLog([string] $Guest, [string] $Path, $Digest) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($Digest -isnot [string] -or $Digest -cne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))) {
        throw "results: $Guest child log differs"
    }
    [Text.UTF8Encoding]::new($false, $true).GetString($bytes) -split '\r?\n'
}

# Bind the bytes to the lines already collected by the launcher with Get-Content.
function Get-AbiWorkerLogDigest([string] $Path, [string[]] $Lines, [string] $Context = 'ABI Cargo') {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $text = [Text.UTF8Encoding]::new($false,$true).GetString($bytes)
    $reader = [IO.StringReader]::new($text)
    try {
        foreach ($line in $Lines) {
            $actual = $reader.ReadLine()
            if (![string]::Equals($actual, $line, [StringComparison]::Ordinal)) { throw "results: $Context log differs" }
        }
        if ($null -ne $reader.ReadLine()) { throw "results: $Context log differs" }
    } finally { $reader.Dispose() }
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
}

# Carry the child's actual launch state through a failed attempt, including a
# fixture scheduled but never started. Only the recorded start is evidence.
function Set-AbiGuestEvidence($Parent, $Package, $Guest, $Matrix) {
    $id = $Package.Id
    $paths = Get-RunPaths $Package.Path
    $path = "$($paths.validation)/result.json"
    $bytes = [IO.File]::ReadAllBytes($path)
    $result = [Text.UTF8Encoding]::new($false,$true).GetString($bytes) | ConvertFrom-Json -NoEnumerate
    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    if ($Guest.receipt -isnot [string] -or $Guest.receipt -cne (Get-RunRelativePath $Matrix.validation $path) -or
        ($null -ne $Guest.receiptSha256 -and ($Guest.receiptSha256 -isnot [string] -or $Guest.receiptSha256 -cne $digest)) -or
        $result.run -isnot [string] -or $result.run -cne $Parent.run -or
        $result.subject -isnot [string] -or $result.subject -cne $Package.Path -or
        $result.addon -isnot [string] -or $result.addon -cne $id -or
        $result.result -isnot [string] -or $result.result -cne $Guest.result) {
        throw "results: $id child identity differs"
    }
    $Guest.receiptSha256 = $digest
    $started = $result.counts.started
    if ($null -ne $started -and ($started -isnot [long] -or $started -notin 0,1)) {
        throw "results: $id invalid worker start count"
    }
    if ($Guest.result -cne 'pass') {
        if ($Guest.entered -isnot [bool] -or $Guest.entered -ne ($started -is [long] -and $started -eq 1)) {
            throw "results: $id worker start differs"
        }
        if ($Guest.entered) {
            if ($Guest.workerSha256 -isnot [string] -or $Guest.workerSha256 -cnotmatch '\A[A-F0-9]{64}\z' -or
                $result.workerSha256 -isnot [string] -or $Guest.workerSha256 -cne $result.workerSha256 -or
                $Guest.workerSha256 -cne $Parent.build.artifacts['wreckshop-worker']) {
                throw "results: $id child identity differs"
            }
            if ($Guest.testLogSha256 -isnot [string] -or $result.testLogSha256 -isnot [string] -or
                $Guest.testLogSha256 -cne $result.testLogSha256 -or
                $Guest.testLogSha256 -cne (Get-AbiWorkerLogDigest "$($paths.logs)/test.log" $Guest.log "$id child")) {
                throw "results: $id child log differs"
            }
        }
        return
    }
    if ($Guest.entered -isnot [bool] -or !$Guest.entered -or $started -isnot [long] -or $started -ne 1) {
        throw "results: $id passed without a worker start"
    }
    foreach ($key in 'workerSha256','testLogSha256','moduleSha256','artifactSha256') {
        if ($Guest[$key] -isnot [string] -or $Guest[$key] -cnotmatch '\A[A-F0-9]{64}\z' -or
            $result.$key -isnot [string] -or $result.$key -cne $Guest[$key]) {
            throw "results: $id child identity differs"
        }
    }
    if ($Guest.workerSha256 -cne $Parent.build.artifacts['wreckshop-worker']) { throw "results: $id child identity differs" }
    $actual = @(Read-GuestWorkerLog $id "$($paths.logs)/test.log" $Guest.testLogSha256)
    if ($actual.Count -ne $Guest.log.Count) { throw "results: $id child log differs" }
    for ($i = 0; $i -lt $actual.Count; $i++) {
        if ($actual[$i] -cne $Guest.log[$i]) { throw "results: $id child log differs" }
    }
}

# The worker currently runs exactly one movement fixture per package.
function Assert-MovementWorkerSuite($Suite) {
    if ($Suite -isnot [hashtable] -or $Suite.Id -isnot [string] -or $Suite.Id -cne 'movement-abi-v2' -or
        $Suite.State -isnot [string] -or $Suite.State -cne 'current' -or
        $Suite.Runner -isnot [string] -or $Suite.Runner -cne 'worker' -or
        $Suite.Abi -isnot [int] -or $Suite.Abi -ne 2 -or
        $Suite.Cases -isnot [array] -or $Suite.Cases.Count -ne 1 -or
        $Suite.Cases[0] -isnot [string] -or $Suite.Cases[0] -cne 'shared-worker-fixture') {
        throw 'No matching movement v2 worker fixture for the declared suite.'
    }
}

# A valid case list alone cannot identify the package, run or loaded bytes.
function Assert-AbiChild($Parent, $Package, $Target, $Child, $Result, $Paths, [string] $RelativeReceipt, [string] $WorkerHash) {
    $id = $Package.Id
    foreach ($pair in @(
        @($Child.receipt, $RelativeReceipt), @($Child.result, 'pass'), @($Child.addon, $id),
        @($Result.result, 'pass'),
        @($Result.workerSha256, $WorkerHash),
        @($Result.run, $Parent.run), @($Result.subject, $Package.Path),
        @($Result.addon, $id), @($Result.language, $Package.Language),
        @($Result.profile, $Target.Profile), @($Result.suite, $Package.Suite),
        @($Result.realm, 'shared'), @($Result.stage, 'complete'),
        @($Result.source.commit, $Parent.source.commit), @($Result.source.diffSha256, $Parent.source.diffSha256)
    )) {
        if ($pair[0] -isnot [string] -or $pair[1] -isnot [string] -or !$pair[1] -or $pair[0] -cne $pair[1]) {
            throw "results: $id child identity differs"
        }
    }
    if ($Result.startedAt -isnot [datetime] -or $Result.finishedAt -isnot [datetime] -or
        $Result.startedAt.Kind -eq 'Unspecified' -or $Result.finishedAt.Kind -eq 'Unspecified' -or
        $Result.startedAt.ToUniversalTime() -ne ([datetimeoffset]$Parent.startedAt).UtcDateTime -or
        $Result.finishedAt.ToUniversalTime() -lt $Result.startedAt.ToUniversalTime() -or
        $Result.finishedAt.ToUniversalTime() -gt [datetime]::UtcNow) {
        throw "results: $id child time differs"
    }
    if ($Result.exitCode -isnot [long] -or $Result.exitCode -ne 0 -or
        $Result.counts.started -isnot [long] -or $Result.counts.started -ne 1 -or
        $Result.counts.fixtures -isnot [long] -or $Result.counts.fixtures -ne 1 -or
        $Result.counts.passed -isnot [long] -or $Result.counts.passed -ne 1) {
        throw "results: $id child did not pass exactly one fixture"
    }
    $direct = $Target.Profile -ceq 'direct'
    $payload = Join-Path $Paths.testing $(if ($direct) { 'addon.wasm' } else { $Target.File })
    $module = if ($direct) { $payload } else { "$data/exports/addons/runtimes/$($Target.Profile).wasm" }
    foreach ($pair in @(@($payload, $Result.artifactSha256), @($module, $Result.moduleSha256))) {
        if ($pair[1] -isnot [string] -or $pair[1] -cne (Get-FileHash -LiteralPath $pair[0]).Hash) {
            throw "results: $id child artifact differs"
        }
    }
}
