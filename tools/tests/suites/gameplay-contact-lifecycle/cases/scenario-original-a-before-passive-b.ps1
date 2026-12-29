param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$toy=New-ToyContactScenarioInputs
$scenario=New-LiveContactDenialScenario $toy.Selection $toy.Anchor
$expectedRows=@(
    '1024 1030 take'
    '1054 1060 right'
    '1055 1061 right'
    '1056 1062 right'
    '1057 1063 right'
    '1074 1080 left'
    '1075 1081 left'
    '1076 1082 left'
    '1094 1100 right'
    '1095 1101 right'
    '1096 1102 right'
    '1097 1103 right'
)
if ($scenario.ClientA.Slot -ne 1 -or $scenario.ClientA.Participant -cne 'A:1' -or
    [Text.Encoding]::ASCII.GetString($scenario.ClientA.Script.Bytes) -cne (($expectedRows -join [char]10)+[char]10) -or
    $scenario.Plan.FirstOfferTick -ne 1024 -or $scenario.Plan.FirstAuthorityTick -ne 1059 -or
    $scenario.Plan.FinalAuthorityTick -ne 1110) {
    throw 'Authored A bytes or original contact window changed.'
}
$passive=Get-LiveContactDenialPassiveRequest $scenario $toy.OriginalA
if ($passive.Participant -cne 'B:1' -or $passive.Slot -ne 2 -or $null -ne $passive.Script -or
    $scenario.ContainsKey('ClientB') -or $toy.OriginalA.Contains('Movement') -or $toy.OriginalA.Contains('Baseline')) {
    throw 'Passive B is not tied solely to original A assignment.'
}
'PASS contact-scenario-a-first-passive-b-without-motion-gate'
