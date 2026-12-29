param($copy)
. Use-Sources $copy
foreach ($name in $libraries) { New-Library $copy $name 0x8160 $runtime }
New-Program "$copy/a.exe" 0x8160 ($runtime + $libraries)
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
# Well-formed, but other files.
foreach ($name in $libraries) { New-Program "$copy/$name" 0x8160 ($runtime + 'user32.dll') }
$other = $libraries | ForEach-Object { "program: $_ differs from its source" }
Assert-Findings (Get-ProgramFindings "$copy/a.exe") $other
# Without a source there is nothing to equal.
foreach ($name in $libraries) { New-Library $copy $name 0x8160 $runtime }
foreach ($folder in 'rust', 'data', 'build') { Remove-Item -LiteralPath "$copy/$folder" -Recurse }
Assert-Findings (Get-ProgramFindings "$copy/a.exe") $other
