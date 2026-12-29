param($copy)
New-Tool $copy
[void][IO.Directory]::CreateDirectory("$copy-elsewhere")
[IO.File]::WriteAllText("$copy-elsewhere/cc.exe", '')
[void](New-Item -ItemType Junction -Path "$copy/lib/linked" -Target "$copy-elsewhere")
Assert-Findings (Compare-ToolRecord $copy 'pins') "refused link $copy/lib/linked"
$refused = try { Write-ToolRecord $copy 'pins'; 'recorded' } catch { $_.Exception.Message }
Assert-Findings $refused "refused link $copy/lib/linked"
