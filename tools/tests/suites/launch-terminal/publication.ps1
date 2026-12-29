# Publication operates on in-memory doubles local to the selected case.
. "$PSScriptRoot/../../../live/session/evidence.ps1"
function Set-Content {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline)] $Value, $LiteralPath, $Encoding)
    process {
        $calls.manifest++
        if ($publication -ceq 'manifest') { throw 'Synthetic manifest failure' }
    }
}
function Get-FileHash {
    [CmdletBinding()]
    param($LiteralPath)
    $calls.hash++
    @{ Hash = 'A' * 64 }
}
function Write-RunReceipt($RunPaths, $Receipt) {
    $calls.receipt++
    if ($publication -ceq 'receipt') { throw 'Synthetic receipt failure' }
    if ($publication -ceq 'downgrade') { $Receipt.result = 'fail'; $Receipt.exitCode = 1 }
}
$calls = @{ manifest = 0; hash = 0; receipt = 0 }
$primary = 'Host exited early with code 1'
$result = @{}
$paths = @{ validation = $CaseRoot }
