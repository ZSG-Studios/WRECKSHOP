#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
$toolsDirectory = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/discovery.ps1"

function Assert-SourceFile([string] $Path) {
    if (!(Test-Path -LiteralPath "$root/$Path" -PathType Leaf) -or
        (Get-Item -LiteralPath "$root/$Path").Length -eq 0) {
        throw "Missing or empty source file: $Path"
    }
}

function Assert-Content([string] $Path, [string] $Pattern) {
    Assert-SourceFile $Path
    if ((Get-Content -LiteralPath "$root/$Path" -Raw) -cnotmatch $Pattern) {
        throw "Unexpected contents in $Path (expected $Pattern)"
    }
}
