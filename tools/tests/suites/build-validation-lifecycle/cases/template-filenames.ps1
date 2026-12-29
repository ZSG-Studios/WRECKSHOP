. "$toolsRoot/windows/validation-lifecycle.ps1"
$xmakeDir=(Import-PowerShellDataFile -LiteralPath "$toolsRoot/windows/packages.psd1").xmake.Directory
$templates="tools/$xmakeDir/xmake/scripts/vsxmake/vsproj/templates"
foreach ($path in 'build/owned/generated.bin','cache/a+b@1.0',"$templates/csproj/#target#.csproj",
        "$templates/sln/ProjConfig(target,mode,arch)","$templates/vcxproj/File.cu(filecu)",
        "$templates/vcxproj.filters/#target#.vcxproj.filters") {
    if (!(Test-SlotPlanFileName $path $xmakeDir)) { throw "Missing ordinary or Xmake template name: $path" }
}
foreach ($path in 'cache/#target#.csproj','build/file(x)','tools/other/file(x)',
        "$templates/csproj/#target#.vcxproj","$templates/sln/File(x)/child",
        "$templates/unknown/File(x)","$templates/sln/File(x):data","$templates/sln/File(x).",
        "$templates/csproj/Project(a,,b)","$templates/sln/File()","$templates/sln/../File(x)","$templates/sln/File*(x)","$templates/sln/File(x)\child",
        'tools/xmake/0.0.0/xmake/scripts/vsxmake/vsproj/templates/csproj/#target#.csproj') {
    if (Test-SlotPlanFileName $path $xmakeDir) { throw "Unexpected template name: $path" }
}
'PASS accepted pinned Visual Studio template leaves only in their Xmake package'
