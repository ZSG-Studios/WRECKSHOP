param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

$rows = @(Get-LivePinSourceRows $fixture $status)
if ($rows.Count -ne 2 -or $rows[0].Path -cne 'game/a.rs' -or $rows[0].Status -cne ' M' -or
    $rows[0].Sha256 -cne 'CA978112CA1BBDCAFAC231B39A23DC4DA786EFF8147C4E72B9807785AFEE48BB' -or
    $rows[1].Path -cne 'game/b.rs' -or $rows[1].Status -cne '??' -or
    $rows[1].Sha256 -cne '3E23E8160039594A33894F6564E1B1348BBD7A0088D42C4ACB73EEAED59C009D') {
    throw 'Modified and untracked identities did not match frozen fixtures.'
}
