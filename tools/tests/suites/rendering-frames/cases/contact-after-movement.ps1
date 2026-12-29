param($Snapshot)
# Require a preceding image with its own pose, receipt and pixels, even when selected alone.
$prior = Get-FrameReadback $Snapshot 'movement'
$contact = Get-FrameReadback $Snapshot 'contact'
if ($prior.status -ne 'needs-human-inspection' -and $contact.status -eq 'needs-human-inspection') {
    $contact.status = 'unavailable'
    $contact.reason = "Preceding movement evidence unavailable: $($prior.reason)"
}
$contact
