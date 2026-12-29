#Requires -Version 7.2
function Assert-ContactDenialCases([string[]] $Rows) {
    $expected = @(
        'exact-12-targets-ordinary-lead','complete-physical-and-fresh-cue',
        'hold-repeat','exit-early','missing-final','missing-denied-read',
        'old-begin-cue','missing-recipient','duplicate-source',
        'coercion-authority-body','coercion-authority-owner','coercion-authority-edge',
        'coercion-cue-role','coercion-cue-body','coercion-cue-begin',
        'coercion-denied-begin','coercion-restored-begin',
        'projected-witness-roundtrip','duplicate-witness-field'
    )
    if ($Rows.Count -ne $expected.Count) { throw 'Contact denial case count mismatch' }
    for ($index = 0; $index -lt $expected.Count; $index++) {
        if ($Rows[$index] -cne "PASS $($expected[$index])") {
            throw "Contact denial case order or ID mismatch at $index"
        }
    }
}

# Keep the registered route and the original command on the same case bodies.
# The original route is entirely in memory and retains its exact text receipts.
function Invoke-ContactSuite {
    param([string]$SuiteRoot,[string]$CaseId,[int]$ExpectedCount,[switch]$LegacyRows)
    $suite=Read-RegisteredSuite $SuiteRoot
    if ($suite.Cases.Count -ne $ExpectedCount) {
        throw "$($suite.Name) expected $ExpectedCount cases in $SuiteRoot/suite.psd1"
    }
    $selector=$suite.Name
    if ($CaseId) { $selector+="/$CaseId" }
    $plan=Resolve-SuiteSelection -Suites @($suite) -Selectors @($selector)
    $outputRoot=if (!$LegacyRows) { New-VerificationRun -Area testing }
    $rows=[Collections.Generic.List[string]]::new()
    $completed=foreach ($entry in $plan.Cases) {
        $source=$entry.File
        try {
            if ([IO.Path]::GetRelativePath($SuiteRoot, $source).Replace('\','/') -cne "cases/$($entry.Id).ps1") {
                throw 'Case ID and relative source path differ.'
            }
            $directory=if ($outputRoot) {
                (New-Item -Path $outputRoot -Name $entry.Id -ItemType Directory -ErrorAction Stop).FullName
            }
            $observed=@(& $source -Inputs @{} -CaseRoot $directory)
            if (!$? -or $observed.Count -ne 1 -or $observed[0] -isnot [string] -or
                !$observed[0].StartsWith('PASS ',[StringComparison]::Ordinal)) {
                throw 'Expected exactly one contact case completion.'
            }
            $rows.Add($observed[0])
            if (!$CaseId -and $suite.Name -ceq 'gameplay-contact-encounter' -and $entry.Id -ceq 'cue-string-id') {
                if ($rows.Count -ne 19) { throw 'Contact cue case count mismatch' }
                $rows.Add('PASS 1 positive and 18 refusals')
            }
            [pscustomobject]@{Id=$entry.Id;File=$source;Result='pass'}
        } catch {
            throw "$($suite.Name)/$($entry.Id) [$source] $($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
        }
    }
    if (!$CaseId -and $suite.Name -ceq 'gameplay-contact-denial') {
        Assert-ContactDenialCases $rows.ToArray()
    }
    $verdict=[pscustomobject]@{
        Suite=$suite.Name
        Scope=if ($CaseId) { 'case' } else { 'suite' }
        Result='pass'
        Cases=@($completed)
    }
    Assert-SuiteResult $plan $verdict
    if ($LegacyRows) { $rows.ToArray() } else { $verdict }
}
