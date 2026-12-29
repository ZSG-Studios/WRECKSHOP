$ErrorActionPreference="Stop"
. "$PSScriptRoot/tuple.ps1"
$fixturePath=Join-Path $PSScriptRoot '../occurrence-closure/cases.ps1'
Assert-EV47CodePin $fixturePath '68A09B0F199B3BE48AE74F1CAB7863D8F7AE8A200AAF3E5019C7866E4DBBBA1E'
$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($fixturePath,[ref]$null,[ref]$errors)
if ($errors.Count) { throw ($errors -join [Environment]::NewLine) }
foreach ($name in 'New-RP35Fixture','New-RP45Case') {
    $definition=$ast.Find({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq $name},$false)
    . ([scriptblock]::Create($definition.Extent.Text))
}
function Invoke-RP46Joint($fixture){
    $fixture.Witness=Read-SH29Witness ($fixture+@{Leg=$fixture.Projection.Leg})
    if ($fixture.Witness.Unavailable) { return @{Status="unavailable"} }
    Assert-LiveTrialOccurrenceClosure @fixture
}
foreach ($leg in 'zero','impaired') {
    $fixture=New-RP45Case $leg
    $terminal=$fixture.AuthorityCapture[-3]
    $terminal.finalTick=$fixture.SegmentAnchorTick+57
    $result=Invoke-RP46Joint $fixture
    if ($result.Status -cne 'proved') { throw "SV55 public shape did not join on $leg" }
    "$leg actual-format synthetic joint: $($result.Status)"
}
foreach ($leg in 'zero','impaired') {
    foreach ($kind in 'missing finalTick','wrong finalTick','string tick','missing tick','string finalTick','early finished','late finished','missing sequence','wrong leg','unfinished','refused','lost','repeated','missing end','lost passive ledger') {
        $fixture=New-RP45Case $leg
        $terminal=$fixture.AuthorityCapture[-3]
        $terminal.finalTick=if ($leg -ceq 'zero') {1057} else {2057}
        $expected='Malformed or mismatched selected Host finish'
        switch ($kind) {
            'missing finalTick' { $terminal.Remove('finalTick') }
            'wrong finalTick' { $terminal.finalTick++ }
            'string tick' { $terminal.tick=[string]$terminal.tick }
            'missing tick' { $terminal.Remove('tick') }
            'string finalTick' { $terminal.finalTick=[string]$terminal.finalTick }
            'early finished' { $terminal.tick--; $expected='Selected Host finish tick differs' }
            'late finished' { $terminal.tick++; $expected='Selected Host finish tick differs' }
            'missing sequence' { $terminal.Remove('sequence') }
            'wrong leg' { $terminal.leg='other' }
            'unfinished' { $terminal.tick--; $terminal.result=$kind; $expected='unavailable' }
            'refused' { $terminal.result=$kind; $expected='unavailable' }
            'lost' { $terminal.result=$kind; $expected='unavailable' }
            'repeated' { $fixture.AuthorityCapture+=@($terminal.Clone()); $expected='Repeated selected Host finish' }
            'missing end' { $terminal.kind='other'; $expected='unavailable' }
            'lost passive ledger' { $fixture.ClientB.Lines[-1]='client_trial_source_end segment_tick=1000 mode=passive ledger=unavailable app_exit_ok=true pf1_closed=Some(true)'; $expected='unavailable' }
        }
        try { $status=(Invoke-RP46Joint $fixture).Status } catch { $status=$_.Exception.Message }
        if ($status -cne $expected) { throw "$leg $kind expected $expected observed $status" }
        "$leg $kind => $status"
    }
}