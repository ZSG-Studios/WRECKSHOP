param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'displaced annotated checkpoint with matching raw digest' 'independently reconstructed plan differs' {
    $bad=($annotated|ConvertTo-Json -Depth 32|ConvertFrom-Json -AsHashtable)
    $bad.Signals['position-hidden'].Tick++
    ReadProjection (Prepare $receipt $bad)
}
