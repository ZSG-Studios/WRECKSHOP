# Finishes a complete run, then the same run with one more expected case, then without
# each required field. Only the first may pass. The others must fail in their receipt
# and by throwing, which fails the command.
function Test-MissingCase([hashtable] $Run, [string[]] $Expected) {
    $cases = [ordered]@{}
    foreach ($id in $Expected) { $cases[$id] = '' }
    foreach ($control in @(
        @{ Name = 'complete'; Result = 'pass' }
        @{ Name = 'missing'; Extra = '0A-EXTRA'; Result = 'fail'; Error = 'results: missing case 0A-EXTRA' }
        @{ Name = 'compiler'; Result = 'fail'; Error = 'Receipt lacks a required field: build.compiler' }
        @{ Name = 'linker'; Result = 'fail'; Error = 'Receipt lacks a required field: build.linker' }
        @{ Name = 'artifacts'; Result = 'fail'; Error = 'Receipt lacks a required field: build.artifacts' }
        @{ Name = 'inputs'; Result = 'fail'; Error = 'Receipt lacks a required field: inputs' }
    )) {
        $paths = $Run.Clone()
        $paths.validation = "$($Run.testing)/n5-$($control.Name)"
        $receipt = New-RunReceipt 'game/platform/world' $launcherInvocation
        $receipt.required = $worldRequired
        $receipt.build.compiler = $receipt.build.linker = 'stand-in'
        $receipt.build.artifacts = @{ standIn = 'stand-in' }
        $receipt.inputPaths = @('stand-in')
        $receipt.inputs = @{ standIn = 'stand-in' }
        switch ($control.Name) {
            { $_ -in 'compiler', 'linker' } { $receipt.build[$_] = 'missing: control' }
            'artifacts' { $receipt.build.artifacts = @{ standIn = 'missing: control' } }
            'inputs' { $receipt.inputs = @{} }
        }
        $threw = $false
        try {
            Complete-WorldRun $paths $receipt @($Expected; if ($control.Extra) { $control.Extra }) $cases @() 6>$null
        } catch { $threw = $true }
        $saved = Get-Content -LiteralPath "$($paths.validation)/result.json" -Raw | ConvertFrom-Json -AsHashtable
        if ($focused) {
            $state.Artifacts["n5-$($control.Name)/result.json"] = Get-ArtifactHash "$($paths.validation)/result.json"
        }
        $fails = $control.Result -ne 'pass'
        if ($saved.result -cne $control.Result -or $saved.error -cne $control.Error -or
            $saved.exitCode -ne [int]$fails -or $threw -ne $fails) {
            "$($control.Name) run: $($saved.result), exit code $($saved.exitCode), threw $threw, $($saved.error)"
        }
    }
}

New-WorldOutcome '0A-N5' @(Test-MissingCase $Run $AllExpected)
