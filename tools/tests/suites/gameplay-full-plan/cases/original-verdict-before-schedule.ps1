param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../authority.ps1"
$openedDisplay=@{Application=$f.Application}
& $readAuthorityRow
$settings=Confirm-ToySettings $f
if (![object]::ReferenceEquals($settings.Native,$row) -or
    ![object]::ReferenceEquals($settings.Accepted,$f.Application.Event.accepted) -or $settings.Native.sequence -ne 6) {
    throw 'Expected retained native settings and independently acquired verdict.'
}
'PASS original Full settings and actual verdict before original schedule'
