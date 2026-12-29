param($copy, $list)
Assert-Findings (Compare-BuiltExports 'ok' (New-Module $list.Names.Exports.direct) 'direct' $list) @()
Assert-Findings (Compare-BuiltExports 'ok' (New-Module $list.Names.Exports.dotnet) 'dotnet' $list) @()
Assert-Findings (Compare-BuiltExports 'bad' (New-Module 'memory', 'wreck_buffer', 'wreck_exchange', 'wreck_load') 'direct' $list) `
    'consumers: bad exports memory, wreck_buffer, wreck_exchange, wreck_load'
