param($copy, $list)
Edit-File "$copy/.gitignore" '/old/' '/older/'
[void][IO.Directory]::CreateDirectory("$copy/old")
Set-Content -LiteralPath "$copy/old/notes.txt" -Value 'x'
git -C $copy add old/notes.txt
$list.Kept.Comparisons = @('game/compare/')
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: Git does not ignore old/'
    'consumers: kept material is tracked: old/notes.txt'
    'consumers: kept inside a deliverable: game/compare/')
