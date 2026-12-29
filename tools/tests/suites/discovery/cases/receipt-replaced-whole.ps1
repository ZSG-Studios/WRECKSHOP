#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    # A second name for the old file keeps its bytes only if the new receipt is renamed
    # over it. Writing into the file, which a stop can cut off, would change both.
    $folder = "$copy/receipt"
    [void][IO.Directory]::CreateDirectory($folder)
    Set-Content -LiteralPath "$folder/result.json" -Value 'old'
    New-Item -ItemType HardLink -Path "$folder/before.json" -Target "$folder/result.json" | Out-Null
    . "$toolsDirectory/runs.ps1"
    $diskSampler = $null
    Write-RunReceipt @{ validation = $folder; logs = "$folder/logs"; testing = "$folder/testing" } ([ordered]@{
            subject = 'x'; run = 'x'; startedAt = [DateTime]::UtcNow.ToString('o'); source = 'x'; platform = 'x'
            command = 'x'; exitCode = 0; result = 'pass'; required = @(); build = @{} })
    $old = (Get-Content -LiteralPath "$folder/before.json" -Raw).Trim()
    $new = Get-Content -LiteralPath "$folder/result.json" -Raw | ConvertFrom-Json
    if ($old -cne 'old' -or $new.result -cne 'pass' -or (Test-Path -LiteralPath "$folder/result.json.tmp")) {
        throw "receipt written in place: old '$old', new '$($new.result)'"
    }
}
