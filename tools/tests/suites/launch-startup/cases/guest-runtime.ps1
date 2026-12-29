$program = 'wreckshop v0.1.0 (game)', 'bevy v0.1.0', 'wasm-bindgen v0.2.0'
Assert-None (Test-Dependencies $program)
foreach ($crate in $guestRuntimes + 'wasmtime-environ', 'wasmi_core', 'wamr-rust-sdk') {
    Assert-Caught (Test-Dependencies ($program + "$crate v1.0.0")) "guest runtime linked: $crate"
}
Assert-Caught (Test-Dependencies 'bevy v0.1.0') 'dependencies do not list wreckshop'
'guest-runtime'
