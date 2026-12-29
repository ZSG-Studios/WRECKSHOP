param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"

foreach ($row in @(
    "4bevy_derive v0.20.1+wreckshop ($derivePath) (proc-macro)|"
    '4bevy_derive v0.20.1+wreckshop (proc-macro) (proc-macro)|'
    '4bevy_derive v0.20.1+wreckshop (proc-macro) (*)|'
)) {
    Assert-GraphFailure 'Unreadable Cargo tree row' { ConvertFrom-LiveCargoTree ($deriveParents + $row) }
}
