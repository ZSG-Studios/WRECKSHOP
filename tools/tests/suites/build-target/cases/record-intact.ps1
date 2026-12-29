param($copy)
New-Tool $copy; Assert-Findings (Compare-ToolRecord $copy 'pins') @()
