# Keep -Check read-only. Give the production scanner an in-memory directory
# listing and require literal lookups for both the cache and its registry.
$homePath = Join-Path $root 'fixture [one]'
$expectedCache = Join-Path $homePath 'registry/cache'
$expectedRegistry = Join-Path $expectedCache 'registry [two]'
function Test-Path {
    [CmdletBinding()]
    param([string] $LiteralPath)
    if ($LiteralPath -cne $expectedCache) { throw 'Unexpected cache root.' }
    return $true
}
function Get-ChildItem {
    [CmdletBinding()]
    param([string] $LiteralPath, [switch] $Directory, [string] $Filter, [switch] $File)
    if ($LiteralPath -ceq $expectedCache -and $Directory) {
        return [pscustomobject]@{ FullName = $expectedRegistry }
    }
    if ($LiteralPath -ceq $expectedRegistry -and $File -and $Filter -ceq '*.crate') {
        return [pscustomobject]@{ Name = 'sample-1.2.3.crate' }
    }
    throw 'Expected the literal registry and a file-only crate filter.'
}
$cached = @(Get-CachedCrates $homePath)
if ($cached.Count -ne 1 -or $cached[0] -cne 'sample-1.2.3.crate') { throw 'Unexpected cached crates.' }
