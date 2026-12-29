param($copy, $list)
$changed = 'consumers: the search scope differs from the one the check holds'
$edits = @(
    { param($l) $l.Names.Search = 'movement|wreck' }
    { param($l) $l.Excluded += @{ Path = 'tools/'; Reason = 'x' } }
    { param($l) $l.Consumers += @{ Id = 'D99'; Path = 'tools/'; Disposition = 'keep'; Note = 'x' } }
    { param($l) $l.AdapterFolders = @() })
foreach ($edit in $edits) {
    $narrowed = New-ControlList
    & $edit $narrowed
    if ($changed -cnotin @(Get-Findings $copy $narrowed)) { throw "scope edit passed: $edit" }
}
