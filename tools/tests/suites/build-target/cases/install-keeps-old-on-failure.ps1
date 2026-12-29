param($copy)
New-Tool $copy
$failure = try { Install-ToolFolder $copy 'other' { throw 'stopped' } 6>$null } catch { $_.Exception.Message }
Assert-Findings $failure 'stopped'
Assert-Findings (Compare-ToolRecord $copy 'pins') @()
$writer = [IO.File]::Open("$copy.install", 'CreateNew', 'Write', 'None')
try {
    $blocked = $false
    try { Install-ToolFolder $copy 'other' { throw 'A second writer started.' } }
    catch [IO.IOException] { $blocked = $true }
    if (!$blocked) { throw 'The competing installation did not refuse the busy folder.' }
    Assert-Findings (Compare-ToolRecord $copy 'pins') @()
} finally { $writer.Dispose() }
