param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$offers = Read-ReplacementOffers 3219
if ($offers.Count -ne 2 -or $offers['3220'].confirmedTick -ne 3219 -or $offers['3240'].action -cne 'right') {
    throw 'Lost the witnessed offer coordinates'
}
[pscustomobject]@{Id='last-confirmation-before-target'}
