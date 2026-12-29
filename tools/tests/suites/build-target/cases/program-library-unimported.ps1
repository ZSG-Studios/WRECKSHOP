param($copy)
. Use-Sources $copy
New-Program "$copy/a.exe" 0x8160 $runtime
New-Library $copy steam_api64.dll 0x8160 $runtime
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
New-Program "$copy/steam_api64.dll" 0x8160 'user32.dll'
New-Program "$copy/vulkan-1.dll" 0x8160 $runtime
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
    'program: steam_api64.dll differs from its source', 'program: vulkan-1.dll is none of our libraries')
