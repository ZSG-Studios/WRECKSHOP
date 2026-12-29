# Archive hashes cover the exact downloaded bytes. toolchain.ps1 records the extracted files.
function Install-ToolArchive {
    param(
        [string] $Name, [string] $Url, [string] $Hash, [string] $Destination,
        [string] $Probe, [int] $Strip, [string] $Member, [string] $FileName, [long] $Size
    )
    if (!$FileName) { $FileName = [IO.Path]::GetFileName(([Uri]$Url).AbsolutePath) }
    $archive = Join-Path $cache $FileName
    $required = Join-Path $Destination $Probe
    $algorithm = switch ($Hash.Length) { 64 { 'SHA256' } 128 { 'SHA512' } default { throw "Missing digest for $Name" } }
    if (!(Test-Path -LiteralPath $archive)) {
        if ($Offline) { throw "Missing offline archive $FileName" }
        Write-Host "Downloading $FileName"
        # --disable comes first, or curl reads the user's own settings.
        $download = "$archive.$([guid]::NewGuid().ToString('N')).partial"
        & "$([Environment]::SystemDirectory)/curl.exe" --disable --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 2 --output $download $Url
        if ($global:LASTEXITCODE) { throw "Download failed for $FileName" }
        if ((Get-FileHash -LiteralPath $download -Algorithm $algorithm).Hash -ne $Hash) {
            throw "Checksum mismatch for $FileName"
        }
        if ($Size -and (Get-Item -LiteralPath $download).Length -ne $Size) { throw "Wrong size for download $FileName" }
        [IO.File]::Move($download, $archive)
    } elseif ((Get-FileHash -LiteralPath $archive -Algorithm $algorithm).Hash -ne $Hash) {
        throw "Checksum mismatch for cached file $archive"
    }
    if ($Size -and (Get-Item -LiteralPath $archive).Length -ne $Size) { throw "Wrong size for cached file $archive" }
    Write-Host "Installing $Name"
    [void][IO.Directory]::CreateDirectory($Destination)
    $options = @('-xf', $archive, '-C', $Destination)
    if ($Strip) { $options += @('--strip-components', $Strip) }
    if ($Member) { $options += $Member }
    & "$([Environment]::SystemDirectory)/tar.exe" @options
    if ($global:LASTEXITCODE) { throw "Extraction failed for $Name ($required)" }
    # Only a Rust library's filename is a pattern. Checkout and destination
    # names can contain literal brackets, including in a validation fixture.
    $leaf = [IO.Path]::GetFileName($Probe)
    $found = if ($leaf.Contains('*')) {
        Get-ChildItem -LiteralPath ([IO.Path]::GetDirectoryName($required)) -Filter $leaf -File -ErrorAction Stop |
            Select-Object -First 1
    } else { Test-Path -LiteralPath $required -PathType Leaf }
    if (!$found) { throw "Extraction failed for $Name ($required)" }
}
