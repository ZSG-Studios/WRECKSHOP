$found = @(Get-ForbiddenPackages (Get-RuntimePackages 'wreckshop'))
if ($focused) {
    $log = "$($Run.logs)/forbidden-game-packages.log"
    $found | Set-Content -LiteralPath $log
    $state.Artifacts['forbidden-game-packages.log'] = Get-ArtifactHash $log
}
$missing = @('bevy_render', 'wgpu' | Where-Object { $_ -cnotin $found } | ForEach-Object { "accepted $_" })
New-WorldOutcome '0A-N3' $missing
