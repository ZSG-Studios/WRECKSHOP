param($copy, $list)
$wasi = "$copy/game/runtime/addon-worker/src/guest/wasi.rs"
$text = Get-Content -LiteralPath $wasi -Raw
Set-Content -LiteralPath $wasi -Value ($text -creplace '\s*"fd_tell",', '') -NoNewline
Assert-Findings (Get-Findings $copy $list) 'consumers: listed dotnet WASI import is not in wasi.rs: fd_tell'
