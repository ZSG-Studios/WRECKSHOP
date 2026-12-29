$framework = "$($paths.monowasi)/runtimes/wasi-wasm/lib/net11.0"
$tool = "$data/build/debug/wreckshop-dotnet-pack.exe"
if (!(Test-Path -LiteralPath "$root/tools/addons/dotnet/pack/Cargo.toml")) { 'consumers: the new validator does not exist yet' }
else {
    Invoke-InWorkspace {
        $cargo = @('build', '--locked', '--package', 'wreckshop-dotnet-pack')
        if ($Offline) { $cargo += '--offline' }
        Invoke-LoggedCargo $cargo
    }
    $run = Invoke-Captured $tool @('check-image', $dotnet.Module, $framework)
    if ($run.Failure) { "consumers: the validator refused the built module: $($run.Failure)" }
    $bytes = [IO.File]::ReadAllBytes($dotnet.Module)
    foreach ($bad in $list.BadModules) {
        $file = "$scratch/$($bad.Id).wasm"
        [IO.File]::WriteAllBytes($file, (New-BadModule $bytes $bad))
        Test-Refusal "bad module $($bad.Id)" ($bad.Message.Replace('{Symbol}', $list.Names.Symbol)) $tool @('check-image', $file, $framework)
    }
}
