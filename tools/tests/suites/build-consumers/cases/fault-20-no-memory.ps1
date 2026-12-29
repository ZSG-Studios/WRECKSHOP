param($copy, $list)
Assert-Findings (Compare-BuiltExports 'bad' (New-Module 'wreck_buffer', 'wreck_exchange') 'direct' $list) `
    'consumers: bad exports wreck_buffer, wreck_exchange'
