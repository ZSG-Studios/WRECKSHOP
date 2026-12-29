param($copy, $list)
Assert-Findings (Compare-BuiltExports 'bad' (New-Module ($list.Names.Exports.direct + 'debug_dump')) 'direct' $list) `
    'consumers: bad exports debug_dump, memory, wreck_buffer, wreck_exchange'
