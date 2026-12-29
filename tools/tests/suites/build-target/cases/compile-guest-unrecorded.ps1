param($copy)
$installed = New-Toolchain $copy
Assert-Findings (Get-GuestAnswer $copy) 'started'
Remove-Item -LiteralPath "$installed/.record"
Assert-Findings (Get-GuestAnswer $copy) "${refused}no file record in $installed"
