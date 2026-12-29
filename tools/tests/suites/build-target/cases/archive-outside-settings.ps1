param($copy)
$before = $env:SystemRoot, $env:CURL_HOME
$cache = $copy
Add-File "$copy/planted/.curlrc" "trace-ascii = `"$($copy.Replace('\', '/'))/trace.txt`""
[void][IO.Directory]::CreateDirectory("$copy/files")
[IO.File]::WriteAllText("$copy/files/tool.exe", '')
& "$([Environment]::SystemDirectory)/tar.exe" -cf "$copy/tool.tar" -C "$copy/files" tool.exe
$hash = (Get-FileHash -LiteralPath "$copy/tool.tar").Hash
try {
    # No program is in the planted system folder. Port 1 on this PC refuses the connection.
    $env:SystemRoot, $env:CURL_HOME = "$copy/planted", "$copy/planted"
    Install-ToolArchive tool 'https://127.0.0.1:1/tool.tar' $hash "$copy/out[1]" 'tool.exe' 6>$null
    Install-ToolArchive tool 'https://127.0.0.1:1/tool.tar' $hash "$copy/out[2]" 'tool*.exe' 6>$null
    $failure = try { Install-ToolArchive tool 'https://127.0.0.1:1/other.tar' $hash "$copy/out" 'tool.exe' 6>$null } catch { $_.Exception.Message }
} finally { $env:SystemRoot, $env:CURL_HOME = $before }
Assert-Findings $failure 'Download failed for other.tar'
foreach ($folder in 'out[1]', 'out[2]') {
    Assert-Findings @(Get-ChildItem -LiteralPath "$copy/$folder" -Name) 'tool.exe'
}
if (Test-Path -LiteralPath "$copy/trace.txt") { throw 'curl read the planted settings.' }
