param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../stage.ps1"

$definition = Join-Path $movementRoot 'experiences/movement/experience.toml'
$original = [IO.File]::ReadAllBytes($definition)
try {
    # Raw UTF-8 BOM, non-ASCII character, and CRLF are all retained.
    [IO.File]::WriteAllBytes($definition, [byte[]]@(0xEF, 0xBB, 0xBF, 0xE2, 0x98, 0x83, 0x0D, 0x0A))
    Assert-LiveProjectIdentity (Get-LiveProjectIdentity $movementRoot) '6BC915D248821D8C4E1ABDD8C2BCEFC4BD609886A31E6C78D5EA96F2BA383C11'
} finally {
    [IO.File]::WriteAllBytes($definition, $original)
}
