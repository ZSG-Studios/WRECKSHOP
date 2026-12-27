# Archive hashes cover the exact downloaded bytes. A completed extraction has a per-package receipt.
function Install-ToolArchive {
    param(
        [string] $Name, [string] $Url, [string] $Hash, [string] $Destination,
        [string] $Probe, [int] $Strip, [string] $Member, [string] $FileName
    )
    if (!$FileName) { $FileName = [IO.Path]::GetFileName(([Uri]$Url).AbsolutePath) }
    $archive = Join-Path $cache $FileName
    $receipt = Join-Path $Destination ".installed-$Name"
    $required = Join-Path $Destination $Probe
    if ((Test-Path -LiteralPath $receipt) -and (Test-Path -Path $required) -and
        (Get-Content -LiteralPath $receipt -Raw).Trim() -eq $Hash) { return }

    $algorithm = switch ($Hash.Length) { 64 { 'SHA256' } 128 { 'SHA512' } default { throw "Missing digest for $Name" } }
    if (!(Test-Path -LiteralPath $archive)) {
        if ($Offline) { throw "Missing offline archive $FileName" }
        Write-Host "Downloading $FileName"
        & "$env:SystemRoot/System32/curl.exe" --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 2 --output "$archive.partial" $Url
        if ($LASTEXITCODE) { throw "Download failed for $FileName" }
        if ((Get-FileHash -LiteralPath "$archive.partial" -Algorithm $algorithm).Hash -ne $Hash) {
            throw "Checksum mismatch for $FileName"
        }
        [IO.File]::Move("$archive.partial", $archive)
    } elseif ((Get-FileHash -LiteralPath $archive -Algorithm $algorithm).Hash -ne $Hash) {
        throw "Checksum mismatch for cached file $archive"
    }
    Write-Host "Installing $Name"
    [void][IO.Directory]::CreateDirectory($Destination)
    $options = @('-xf', $archive, '-C', $Destination)
    if ($Strip) { $options += @('--strip-components', $Strip) }
    if ($Member) { $options += $Member }
    & "$env:SystemRoot/System32/tar.exe" @options
    if ($LASTEXITCODE -or !(Test-Path -Path $required)) { throw "Extraction failed for $Name ($required)" }
    [IO.File]::WriteAllText($receipt, $Hash)
}
