#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

Assert-Content 'xmake.lua' '\{nil, "incompatible-sha256", "kv", nil,'
Assert-Content 'xmake.lua' 'if mode == "Protocol" then\s+if not incompatible_digest or #incompatible_digest ~= 64 or not incompatible_digest:match\("\^%x\+\$"\) then'
Assert-Content 'xmake.lua' '(?m)^\s*elseif incompatible_digest then\r?\n\s*raise\("--incompatible-sha256 requires --mode=Protocol\."\)'
Assert-Content 'xmake.lua' 'if incompatible_digest then raise\("--incompatible-sha256 applies only to live-session\."\) end'
Assert-Content 'xmake.lua' 'if mode == "Protocol" then\s+table\.insert\(args, "-IncompatibleSha256"\)\s+table\.insert\(args, incompatible_digest:upper\(\)\)'
Assert-Content 'tools/live/session.ps1' '\[ValidatePattern\(''\\A\[0-9A-Fa-f\]\{64\}\\z''\)\]\[string\] \$IncompatibleSha256,'
Assert-Content 'tools/live/session.ps1' '\$modeIsProtocol -ne \[bool\]\$IncompatibleSha256'
Assert-Content 'xmake.lua' 'command\s*==\s*"build-incompatible-client"'
Assert-Content 'tools/wreckshop.ps1' '\$Command\s+-eq\s+''build-incompatible-client'''
Assert-Content 'tools/live/roles.ps1' 'client/wreckshop-client-incompatible\.exe'
Assert-Content 'game/Cargo.toml' '(?m)^test-incompatible-client\s*=\s*\["client"\]'
