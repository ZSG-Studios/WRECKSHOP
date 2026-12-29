param($copy)
$library = "$copy/steam_api64.dll"
New-Program "$copy/a.exe" 0x8160 ($runtime + 'steam_api64.dll')
. Use-Sources $copy
New-Library $copy steam_api64.dll 0x8160
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
$other = 'program: steam_api64.dll differs from its source'
$damaged = 'program: steam_api64.dll is damaged or no Windows program', $other
foreach ($text in '', 'MZ', 'This is a text file and no library.') {
    [IO.File]::WriteAllText($library, $text)
    Assert-Findings (Get-ProgramFindings "$copy/a.exe") $damaged
}
# The whole header, but not the section it describes.
New-Program $library 0x8160
[IO.File]::WriteAllBytes($library, [IO.File]::ReadAllBytes($library)[0..0x1ff])
Assert-Findings (Get-ProgramFindings "$copy/a.exe") $damaged
New-Program $library 0x8160 -Machine 0x14c
Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: steam_api64.dll is built for I386, a.exe for Amd64', $other
