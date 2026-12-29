param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../authority.ps1"
MustRefuse 'settings row outside Full' 'outside independently reviewed Full' {
    $openedDisplay=$null
    & $readAuthorityRow
}
