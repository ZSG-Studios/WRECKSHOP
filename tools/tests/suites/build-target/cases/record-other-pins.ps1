param($copy)
New-Tool $copy
Assert-Findings (Compare-ToolRecord $copy 'other') "$copy was installed from other pins"
