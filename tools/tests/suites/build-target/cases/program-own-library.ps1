param($copy)
. Use-Sources $copy
New-Program "$copy/a.exe" 0x8160 ($runtime + 'bevy_dylib.dll')
Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe lacks bevy_dylib.dll beside it'
New-Library $copy bevy_dylib.dll 0x8160 $runtime
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
New-Library $copy bevy_dylib.dll 0x8140 'KERNEL32.dll', 'msvcrt.dll'
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
    'program: bevy_dylib.dll imports msvcrt.dll', 'program: bevy_dylib.dll does not import the Universal C Runtime',
    'program: bevy_dylib.dll has header flags 0x8140')
