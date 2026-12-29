#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

Assert-Content 'xmake.lua' 'local pins_script = path\.join\(tools,\s*"live",\s*"pins\.ps1"\)'
Assert-Content 'xmake.lua' '\["live-pin-snapshot"\]\s*=\s*\{pins_script,\s*mode\s*=\s*"-Snapshot"'
Assert-Content 'xmake.lua' '\["live-pin-verify"\]\s*=\s*\{pins_script,\s*mode\s*=\s*"-VerifySource"'
Assert-Content 'xmake.lua' '\["live-project-identity"\]\s*=\s*\{pins_script,\s*"-StageManifest",\s*mode\s*=\s*"-ProjectIdentity"'
Assert-Content 'xmake.lua' '\["live-pin-capture"\]\s*=\s*\{pins_script,\s*"-StageManifest",\s*required'
Assert-Content 'tools/wreckshop.ps1' '\$Command\s+-eq\s+''live-normalize'''
