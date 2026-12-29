param($copy, $list)
$vectors = "$copy/game/runtime/addon-worker/src/check/cases.rs"
$start = '1, 15, 2, 0], [48, 2, 17, 3, 41, 7, MINUS_1, MINUS_320, 16, 3, 1, 0]),'
# A nested comment, which an unnested match would end early.
Edit-File $vectors $start "/* /* */ $start */"
Edit-File "$copy/tools/addons/scripts.ps1" "'--target=wasm32-wasip1', '-mexec-model=reactor'" `
    "# '--target=wasm32-wasip1', '-mexec-model=reactor'`n"
Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" 'API(wreck_exchange)' '// API(wreck_exchange)'
Edit-File "$copy/sdk/runtimes/dotnet/framework.s" '.globl core_image' '# .globl core_image'
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: shim symbol core_image is gone from sdk/runtimes/dotnet/framework.s'
    'consumers: worker vector: move and contact reply is gone from game/runtime/addon-worker/src/check/cases.rs'
    'consumers: worker vector: move and contact request is gone from game/runtime/addon-worker/src/check/cases.rs'
    'consumers: script reactor build is gone from tools/addons/scripts.ps1'
    'consumers: shim export exchange is gone from sdk/runtimes/dotnet/reactor.c')
