param($copy)
Assert-Findings (Compare-ToolRecord $copy 'pins') "missing folder $copy"
