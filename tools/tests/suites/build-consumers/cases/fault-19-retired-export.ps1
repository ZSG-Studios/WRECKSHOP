param($copy, $list)
Assert-Findings (Compare-BuiltExports 'bad' (New-Module ($list.Names.Exports.direct + 'egp_buffer')) 'direct' $list) `
    'consumers: bad exports egp_buffer, memory, wreck_buffer, wreck_exchange'
