# The library path defines helpers only. All written bytes belong to this case.
$pinScript = [IO.Path]::GetFullPath("$PSScriptRoot/../../../live/pins.ps1")
. $pinScript
$fixture = $CaseRoot
$revision = '0123456789abcdef0123456789abcdef01234567'
$reviewed = 'A' * 64

function Write-Fixture([string] $Path, [string] $Text) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    [IO.File]::WriteAllText($Path, $Text)
}

function Assert-PinFailure([string] $Message, [scriptblock] $Action) {
    try { & $Action | Out-Null }
    catch {
        if ($_.Exception.Message.Contains($Message)) { return }
        throw
    }
    throw "Expected refusal: $Message"
}

Write-Fixture (Join-Path $fixture 'game/a.rs') 'a'
Write-Fixture (Join-Path $fixture 'game/b.rs') 'b'
$status = "?? game/b.rs$([char]0) M game/a.rs$([char]0)"
