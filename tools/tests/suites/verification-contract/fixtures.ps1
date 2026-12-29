#Requires -Version 7.2
# Synthetic manifests use inert scripts. Discovery and planning must never start them.
function New-ContractRegistry([string] $CaseRoot, [string] $Omit, [string] $From, [string] $To) {
    $root = [IO.Path]::GetFullPath((Join-Path $CaseRoot 'suites'))
    foreach ($name in 'alpha', 'beta') {
        $directory = Join-Path $root $name
        [void][IO.Directory]::CreateDirectory((Join-Path $directory 'cases'))
        $text = @"
@{
    Name = '$name'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'first'; File = 'cases/first.ps1' }
        @{ Id = 'second'; File = 'cases/second.ps1' }
    )
}
"@
        if ($name -ceq 'alpha' -and $From) {
            if (!$text.Contains($From)) { throw "Unknown manifest fragment $From" }
            $text = $text.Replace($From, $To)
        }
        Set-Content -LiteralPath "$directory/suite.psd1" -Value $text
        foreach ($file in 'run.ps1', 'cases/first.ps1', 'cases/second.ps1') {
            if ($name -ceq 'alpha' -and $file -ceq $Omit) { continue }
            Set-Content -LiteralPath "$directory/$file" -Value "throw 'Unexpected fixture execution'"
        }
    }
    return $root
}

function Assert-ContractRefusal([scriptblock] $Action, [string[]] $Reasons, [string] $MissingFile) {
    try { $null = & $Action }
    catch {
        if ($MissingFile -and $_.CategoryInfo.Category -eq 'ObjectNotFound' -and
            ([string]$_.TargetObject).Replace('\', '/').EndsWith("/alpha/$MissingFile", [StringComparison]::Ordinal)) {
            return
        }
        foreach ($reason in $Reasons) {
            if ($reason -and $_.Exception.Message.StartsWith($reason, [StringComparison]::Ordinal)) { return }
        }
        throw
    }
    throw 'The coordinator accepted an invalid verification request or result.'
}

function Assert-ManifestRefusal([string] $CaseRoot, [string] $Omit, [string] $From, [string] $To, [string] $Reason) {
    $baseline = New-ContractRegistry -CaseRoot (Join-Path $CaseRoot 'baseline')
    if (@(Get-RegisteredSuites -Root $baseline).Count -ne 2) { throw 'Expected two baseline suites.' }
    $changed = New-ContractRegistry -CaseRoot (Join-Path $CaseRoot 'changed') -Omit $Omit -From $From -To $To
    if ($Omit) { Assert-ContractRefusal { Get-RegisteredSuites -Root $changed } -MissingFile $Omit }
    else { Assert-ContractRefusal { Get-RegisteredSuites -Root $changed } -Reasons $Reason }
}

function Assert-SelectionRefusal([string] $CaseRoot, [string[]] $Selectors, [string] $Reason) {
    $root = New-ContractRegistry -CaseRoot $CaseRoot
    $suites = @(Get-RegisteredSuites -Root $root)
    $plans = @(Resolve-SuiteSelection -Suites $suites -Selectors @('beta/second', 'alpha'))
    if ($plans.Count -ne 2 -or $plans[0].Name -cne 'beta' -or $plans[1].Name -cne 'alpha') {
        throw 'The baseline batch lost its selection order.'
    }
    Assert-ContractRefusal { Resolve-SuiteSelection -Suites $suites -Selectors $Selectors } -Reasons $Reason
}

function Assert-ResultRefusal([string] $CaseRoot, [scriptblock] $Change, [switch] $Focused, [switch] $WrapResult) {
    $root = New-ContractRegistry -CaseRoot $CaseRoot
    $suites = @(Get-RegisteredSuites -Root $root)
    $selector = if ($Focused) { 'alpha/second' } else { 'alpha' }
    $plans = @(Resolve-SuiteSelection -Suites $suites -Selectors @($selector))
    if ($plans.Count -ne 1) { throw "Expected one plan for $selector." }
    $plan = $plans[0]
    $ids = @(if ($Focused) { 'second' } else { 'first', 'second' })
    $verdict = [pscustomobject]@{
        Suite = 'alpha'
        Scope = if ($Focused) { 'case' } else { 'suite' }
        Result = 'pass'
        Cases = @(foreach ($id in $ids) {
            [pscustomobject]@{
                Id = $id
                File = [IO.Path]::Combine($root, 'alpha', 'cases', "$id.ps1")
                Result = 'pass'
            }
        })
    }
    # Establish a matching result first. A broken baseline must fail the negative control.
    $null = Assert-SuiteResult -Plan $plan -Result $verdict
    if ($WrapResult) { $verdict = @($verdict) }
    else { & $Change $verdict }
    $reasons = 'alpha requires one passing ', 'Unexpected, failed or repeated case alpha/'
    Assert-ContractRefusal { Assert-SuiteResult -Plan $plan -Result $verdict } -Reasons $reasons
}

# Use the real shared dispatcher. Only the two case bodies are synthetic.
function New-DispatchFixture([string] $CaseRoot, [string] $First, [string] $Second) {
    $root = New-ContractRegistry -CaseRoot $CaseRoot
    $suite = Join-Path $root 'alpha'
    $setup = @'
param([hashtable] $Inputs, [string] $CaseRoot)
if ($Inputs.Token -cne 'original' -or $Inputs.Nested.ValuesList[0] -cne 'original' -or
    !(Test-Path -LiteralPath $CaseRoot -PathType Container)) {
    throw 'The dispatcher did not prepare fresh inputs and a case directory.'
}
$Inputs.Token = 'consumed'
$Inputs.Nested.ValuesList[0] = 'consumed'
Add-Content -LiteralPath $Inputs.TracePath -Value $CaseRoot
'@
    Set-Content -LiteralPath "$suite/cases/first.ps1" -Value @($setup, $First)
    Set-Content -LiteralPath "$suite/cases/second.ps1" -Value @($setup, $Second)
    @{
        SuiteRoot = $suite
        Inputs = @{
            Token = 'original'
            Nested = @{ ValuesList = @('original', 'untouched') }
            TracePath = Join-Path $CaseRoot 'visits.txt'
        }
    }
}

function Assert-DispatchVisits([hashtable] $Dispatch, [string[]] $Expected) {
    $paths = @(Get-Content -LiteralPath $Dispatch.Inputs.TracePath -ErrorAction Stop)
    $ids = @($paths | ForEach-Object { Split-Path -Leaf $_ })
    if (($ids -join ',') -cne ($Expected -join ',') -or $Dispatch.Inputs.Token -cne 'original' -or
        ($Dispatch.Inputs.Nested.ValuesList -join ',') -cne 'original,untouched') {
        throw "Observed visits [$($ids -join ',')] or changed caller inputs."
    }
}

function Assert-DispatchFailure([string] $CaseRoot, [string] $Body, [string] $Message) {
    $dispatch = New-DispatchFixture -CaseRoot $CaseRoot -First $Body
    $path = [IO.Path]::Combine($dispatch.SuiteRoot, 'cases', 'first.ps1')
    Assert-ContractRefusal { Invoke-RegisteredSuite @dispatch } -Reasons "alpha/first [$path] $Message"
    Assert-DispatchVisits $dispatch @('first')
}

function Get-DispatchEvidence([string] $CaseRoot) {
    $dispatch = New-DispatchFixture -CaseRoot $CaseRoot
    $suite = Read-RegisteredSuite -SuiteRoot $dispatch.SuiteRoot
    $plan = Resolve-SuiteSelection -Suites @($suite) -Selectors @('alpha')
    $stream = @(Invoke-RegisteredSuite @dispatch)
    Assert-DispatchVisits $dispatch @('first', 'second')
    if ($stream.Count -ne 1) { throw 'The successful suite must emit one verdict.' }
    $null = Assert-SuiteResult -Plan $plan -Result $stream[0]
    [pscustomobject]@{ Plan = $plan; Verdict = $stream[0] }
}
