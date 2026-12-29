# The launcher and registered checks share the same isolated installation and Astro build.
function New-WebsiteDistribution([string] $Testing, [string] $Logs, [string] $LockHash, [bool] $UseOffline) {
    $stage = Join-Path $Testing 'website'
    $dist = Join-Path $Testing 'dist'
    $node = "$($paths.node)/node.exe"
    if ((Test-Path -LiteralPath $stage) -or (Test-Path -LiteralPath $dist)) {
        throw "Website output already exists in $Testing."
    }
    [void][IO.Directory]::CreateDirectory($Logs)
    [void][IO.Directory]::CreateDirectory($stage)
    foreach ($name in 'package.json','package-lock.json','astro.config.mjs','src') {
        Copy-Item -LiteralPath "$root/website/$name" -Destination $stage -Recurse
    }
    Copy-Item -LiteralPath "$root/documents" -Destination $Testing -Recurse
    if ((Get-FileHash -LiteralPath "$stage/package-lock.json").Hash -cne $LockHash) {
        throw 'Website lockfile changed during staging.'
    }
    Push-Location -LiteralPath $stage
    $priorTelemetry = $env:ASTRO_TELEMETRY_DISABLED
    try {
        $env:ASTRO_TELEMETRY_DISABLED = '1'
        $compilerLog = "$($Logs)/install.log"
        $install = @('ci','--ignore-scripts','--no-fund','--no-audit','--cache',"$data/cache/npm")
        if ($UseOffline) { $install += '--offline' }
        Invoke-Compiler $node "$($paths.node)/node_modules/npm/bin/npm-cli.js" @install
        $compilerLog = "$($Logs)/build.log"
        $astro = Get-Content -LiteralPath 'node_modules/astro/package.json' -Raw | ConvertFrom-Json
        $locked = Get-Content -LiteralPath 'package-lock.json' -Raw | ConvertFrom-Json -AsHashtable -Depth 64
        if (!$astro.version -or $astro.version -cne $locked.packages['node_modules/astro'].version) {
            throw 'The installed Astro version differs from the website lockfile.'
        }
        $bin = $astro.bin
        $entry = if ($bin -is [string]) { $bin } else { $bin.astro }
        Invoke-Compiler $node "node_modules/astro/$entry" build
    } finally {
        [Environment]::SetEnvironmentVariable('ASTRO_TELEMETRY_DISABLED', ($priorTelemetry ?? [NullString]::Value), 'Process')
        Pop-Location
    }
    [pscustomobject]@{ Dist = $dist; Astro = $astro.version }
}

function Get-WebsiteInputs {
    'website/package.json', 'website/package-lock.json', 'website/astro.config.mjs', 'website/src',
        'documents', 'tools/website/build.ps1', 'tools/windows/packages.psd1', 'tools/workspace.ps1',
        'tools/discovery.ps1', 'tools/runs.ps1', 'tools/wreckshop.ps1',
        'tools/tests/suites/build-website', 'tools/tests/suites/build-selection.ps1', 'tools/tests/suite-registry.ps1'
}

function Get-WebsitePages([string] $Dist) {
    Get-ChildItem -LiteralPath $Dist -Filter index.html -Recurse -File |
        ForEach-Object { Get-RunRelativePath $Dist $_.FullName }
}

function Build-Website {
    $subject = 'website/build'
    $run = Get-RunPaths $subject
    $receipt = New-RunReceipt $subject $launcherInvocation
    try {
        $receipt.inputPaths = @(Get-WebsiteInputs)
        $receipt.lockSha256 = (Get-FileHash -LiteralPath "$root/website/package-lock.json" -ErrorAction Stop).Hash
        $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
        $receipt.build.nodeSha256 = (Get-FileHash -LiteralPath "$($paths.node)/node.exe").Hash
        $site = New-WebsiteDistribution $run.testing $run.logs $receipt.lockSha256 ([bool]$Offline)
        $dist = $site.Dist
        $receipt.pages = @(Get-WebsitePages $dist)
        . "$PSScriptRoot/../tests/suites/build-website/checks.ps1"
        $verified = Invoke-WebsiteChecks -Dist $dist -Pages $receipt.pages -Selection (Get-WebsiteSelection) -Legacy
        $receipt.checks = @($verified.Cases.Id)
        $receipt.build.role = 'static website'
        $receipt.build.compiler = "Astro $($site.Astro) with Node.js pin $($toolPackages.node.Directory.Split('/')[1])"
        $receipt.build.linker = 'missing: the website build has no native linker'
        $receipt.build.artifacts = Get-InputHashes $dist @('index.html','guides/check-an-addon/index.html','pagefind/pagefind.js')
        $receipt.required = @('compiler','nodeSha256','artifacts')
        $state = Get-ResultState $root $receipt.inputs $receipt.inputPaths
        if ($state -cne 'current') { throw "Website inputs changed during build: $state" }
        $receipt.exitCode = 0
        $receipt.result = 'pass'
        Write-Host "Verified website in $dist"
    } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] {
        throw
    } catch {
        if (!$receipt.exitCode) { $receipt.exitCode = 1 }
        $receipt.result = 'fail'
        $receipt.error = $_.Exception.Message
        throw
    } finally {
        Write-RunReceipt $run $receipt
    }
}
