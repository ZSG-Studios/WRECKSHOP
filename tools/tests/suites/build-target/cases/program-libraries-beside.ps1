param($copy)
. Use-Sources $copy
New-Program "$copy/a.exe" 0x8160 ($runtime + 'steam_api64.dll' + 'bevy_dylib.dll')
New-Library $copy bevy_dylib.dll 0x8160 ($runtime + 'std-0123456789abcdef.dll')
# Another maker's library and Rust's own need not follow our header rules, only bring what they import.
New-Library $copy std-0123456789abcdef.dll 0x8120 'KERNEL32.dll'
New-Library $copy steam_api64.dll 0x8120 'KERNEL32.dll', 'steam_api64.dll'
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
Remove-Item -LiteralPath "$copy/std-0123456789abcdef.dll"
Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: bevy_dylib.dll lacks std-0123456789abcdef.dll beside it'
