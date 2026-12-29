#Requires -Version 7.2
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../readers.ps1"

function Read-EV50FixturePaths([string]$Case) {
    $dir = Join-Path $PSScriptRoot "../paired-fixtures/$Case"
    $paths=@{}; $sha=@{}
    foreach ($name in 'Manifest','References','zero','impaired') {
        $paths[$name] = Join-Path $dir "$name.json"
        $sha[$name] = (Get-FileHash -LiteralPath $paths[$name]).Hash
    }
    @{Paths=$paths; ReviewedSha256=$sha}
}
$positive = Read-EV50FixturePaths positive
$expected = @{
    Manifest='0AD1718397D8EE3D82B5D3C5AE254543ADA0EF258128AA3A726A5DACA3528240'
    References='0958881855E93684804FDDEBCEFDABBB567AD57E95D32EB983388BB6B994CC0A'
    zero='22A7A4AE376A175E45D8E5ED791A718BA763D83B69FC7F894EFF7A9F61DD192A'
    impaired='E4745B6E2ADA2B9412B9BF3B94F9DF8E99B15E91092E54140CBED3D284782749'
}
foreach ($k in $expected.Keys) {
    if ($positive.ReviewedSha256[$k] -cne $expected[$k]) { throw "Original EV48 fixture changed: $k" }
}
$result=Invoke-EV47GameplayComparison @positive
if ($result.Result -cne 'pass' -or ($result.Legs.Leg -join '/') -cne 'impaired/zero' -or
    ($result.Legs.Effects -join '/') -cne '4/5' -or ($result.Legs.SamplesPerRole -join '/') -cne '58/58' -or
    ($result.Legs.CueTick -join '/') -cne '2017/1016' -or ($result.Legs.FinalTick -join '/') -cne '2057/1057') {
    throw 'Unexpected result on the original synthetic pair'
}
$result.Legs | Select-Object Leg,Effects,SamplesPerRole,CueTick,FinalTick