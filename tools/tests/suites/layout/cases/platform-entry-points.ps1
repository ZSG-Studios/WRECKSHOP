#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

Assert-Content 'Cargo.toml' '(?m)^wasmtime\s*=\s*\{\s*path\s*=\s*"engine/wasmtime/crates/wasmtime"'
Assert-SourceFile 'engine/wasmtime/crates/wasmtime/Cargo.toml'
Assert-Content 'game/Cargo.toml' '(?s)\[\[bin\]\]\s*name\s*=\s*"wreckshop"\s*path\s*=\s*"main\.rs"'
Assert-Content 'game/runtime/launch/mod.rs' '"--catalog"'
Assert-Content 'game/runtime/launch/mod.rs' '"--startup"'
Assert-Content 'game/runtime/launch/mod.rs' '"--host"'
Assert-Content 'game/runtime/launch/mod.rs' '"--join"'
Assert-Content 'tools/live/session.ps1' '\$subject\s*=\s*''experiences/movement/multiplayer'''
