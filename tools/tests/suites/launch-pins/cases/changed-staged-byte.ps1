param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

# Frozen vectors assembled independently from the NET4 byte recipe with explicit little-endian fields.
$oneByte = [ordered]@{
    'experiences/movement/experience.toml' = '731E375C3D9B9F228532BC10012643DF6BA9AB39D8B7A899DF0C598F50CF1999'
    'experiences/movement/shared/profile.toml' = '917EF57D87E74B8D58587DA174B95BF08723F3AA2101DCB7910A802D9906DE4A'
    'experiences/movement/client/profile.toml' = '5AA89BAF9C9EDDA0CC6724349B89DB6CF65F00E3FCE7223CC7E6BA35FA3484DC'
    'experiences/movement/server/profile.toml' = '8DFF688A1ED1F1F6C1045FEA9477CF1C5A97660B7F6B9EBA9DB9B369A9849115'
    'addons/rust/movement/addon.toml' = 'AB1871ADAB71BBA2FE116C92C41B842C449D51DFE41097A7E119C9DC4BBD74CA'
    'addons/rust/movement/client/profile.toml' = '94688BA4B864EAD82C8327E53713DE3EC5BE7978FC07499E2433B02F68BA3751'
    'addons/rust/movement/server/profile.toml' = '7F31DC0984A431E491C98DC9184B7695A1BF37C2664D1AC927B269C9B0F72A35'
    '.data/exports/addons/rust/movement/addon.wasm' = '16C7C1641B130CDEE67D97D03C0C237796F4B65B9E01A4BB2ACC3905B11576F2'
}
foreach ($row in $files) {
    $file = Join-Path $stageRoot $row.path
    $original = [IO.File]::ReadAllBytes($file)
    $changed = [byte[]] $original.Clone()
    $changed[0] = $changed[0] -bxor 1
    try {
        [IO.File]::WriteAllBytes($file, $changed)
        Assert-PinFailure 'Staged input differs' { Get-LivePinStage $fixture $manifestPath $roles }
        $identity = Get-LiveProjectIdentity $movementRoot
        $expected = if ($row.path.StartsWith('movement/') -and $oneByte.Contains($row.workspacePath)) {
            Assert-PinFailure 'changed after verification' {
                Get-LiveProjectIdentity -MovementRoot $movementRoot -VerifiedFiles $result.Files -Schema 2
            }
            $oneByte[$row.workspacePath]
        } else {
            $baseline
        }
        Assert-LiveProjectIdentity $identity $expected
    } finally {
        [IO.File]::WriteAllBytes($file, $original)
    }
}
