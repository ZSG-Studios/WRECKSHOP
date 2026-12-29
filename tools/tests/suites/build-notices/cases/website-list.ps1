$current = [IO.File]::ReadAllText($noticesPath).Replace("`r`n", "`n")
$document = Set-Block $current 'website' @(Get-WebsiteList)
Compare-NoticeText 'THIRD-PARTY-NOTICES.md' $current $document
