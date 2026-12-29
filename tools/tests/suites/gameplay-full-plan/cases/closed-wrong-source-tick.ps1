param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../bridge.ps1"
$field='anchorSourceTick'
MustRefuse "wrong closed $field" 'Closed launcher anchor differs' {
    $foreign=$launch.Clone(); $foreign[$field]++
    ConvertTo-FullDisplayNormalizationReview $bytes $externalPin $planBytes $foreign
}
