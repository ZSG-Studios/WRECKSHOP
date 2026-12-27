function Build-Website {
    $subject = 'website/build'
    $run = Get-RunPaths $subject
    $receipt = New-RunReceipt $subject $launcherInvocation
    $receipt.lockSha256 = (Get-FileHash "$root/website/package-lock.json").Hash
    $stage = "$($run.testing)/website"
    $node = "$($paths.node)/node.exe"
    try {
        [void][IO.Directory]::CreateDirectory($run.logs)
        [void][IO.Directory]::CreateDirectory($stage)
        foreach ($name in 'package.json','package-lock.json','astro.config.mjs','src') {
            Copy-Item -LiteralPath "$root/website/$name" -Destination $stage -Recurse
        }
        Copy-Item -LiteralPath "$root/documents" -Destination $run.testing -Recurse
        Push-Location $stage
        $priorTelemetry = $env:ASTRO_TELEMETRY_DISABLED
        try {
            $env:ASTRO_TELEMETRY_DISABLED = '1'
            $compilerLog = "$($run.logs)/install.log"
            $install = @('ci','--ignore-scripts','--no-fund','--no-audit','--cache',"$data/cache/npm")
            if ($Offline) { $install += '--offline' }
            Invoke-Compiler $node "$($paths.node)/node_modules/npm/bin/npm-cli.js" @install
            $compilerLog = "$($run.logs)/build.log"
            $bin = (Get-Content node_modules/astro/package.json -Raw | ConvertFrom-Json).bin
            $entry = if ($bin -is [string]) { $bin } else { $bin.astro }
            Invoke-Compiler $node "node_modules/astro/$entry" build
        } finally {
            $env:ASTRO_TELEMETRY_DISABLED = $priorTelemetry
            Pop-Location
        }
        $dist = "$($run.testing)/dist"
        $receipt.pages = @(Get-ChildItem $dist -Filter index.html -Recurse |
            ForEach-Object { Get-RunRelativePath $dist $_.FullName })
        if ($receipt.pages -notcontains 'index.html' -or
            $receipt.pages -notcontains 'guides/check-an-addon/index.html' -or
            !(Select-String -Quiet -SimpleMatch -Pattern 'movement-rust' -LiteralPath "$dist/guides/check-an-addon/index.html") -or
            !(Test-Path "$dist/pagefind/pagefind.js")) {
            throw 'Missing website home, Rust guide content or search index.'
        }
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
