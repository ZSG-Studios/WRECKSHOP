$packages = @(Get-RuntimePackages 'wreckshop-world')
$Receipt.packages = @($packages | ForEach-Object { "$($_.Name) $($_.Version)" })
if ($focused) {
    $log = "$($Run.logs)/world-runtime.log"
    $Receipt.packages | Set-Content -LiteralPath $log
    $state.Artifacts['world-runtime.log'] = Get-ArtifactHash $log
}
New-WorldOutcome '0A-G1' (Test-WorldGraph $packages)
