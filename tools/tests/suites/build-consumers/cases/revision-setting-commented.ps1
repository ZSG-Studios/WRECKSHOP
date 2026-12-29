param($copy, $list)
$source = "$copy/tools/addons/dotnet/build.ps1"
$keep = Get-Content -LiteralPath $source -Raw
if (!(Test-RevisionSetting $source)) { throw 'the setting was not found' }
$line = "'-p:IncludeSourceRevisionInInformationalVersion=false'"
foreach ($off in "<#`n        $line`n        #>", "# $line", $line.Replace('false', 'true')) {
    Edit-File $source $line $off
    if (Test-RevisionSetting $source) { throw "still passes with: $off" }
    Set-Content -LiteralPath $source -Value $keep -NoNewline
}
