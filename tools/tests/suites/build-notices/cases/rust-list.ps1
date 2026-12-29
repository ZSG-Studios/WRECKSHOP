$current = [IO.File]::ReadAllText($noticesPath).Replace("`r`n", "`n")
$document = Set-Block $current 'rust' @(Get-RustSections $windows $other)
Compare-NoticeText 'THIRD-PARTY-NOTICES.md' $current $document
