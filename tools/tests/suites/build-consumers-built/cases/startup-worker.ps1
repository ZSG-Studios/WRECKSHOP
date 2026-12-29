foreach ($product in $products) {
    $arguments = @('--check-addon', $product.Profile) + @($(if (!$product.Direct) { $product.Module }))
    $run = Invoke-Captured $worker ($arguments + $product.Payload)
    if ($run.Failure) { "consumers: worker refused movement-$($product.Language): $($run.Failure)" }
    # Control: a damaged first byte, refused while loading.
    $bytes = [IO.File]::ReadAllBytes($product.Payload)
    $bytes[0] = $bytes[0] -bxor 0xFF
    $damaged = "$scratch/damaged-$($product.Language)"
    [IO.File]::WriteAllBytes($damaged, $bytes)
    $message = $product.Direct ? 'magic header not detected' : 'guest rejected payload'
    Test-Refusal "a damaged movement-$($product.Language)" $message $worker ($arguments + $damaged)
}
# Control: the Luau guest with one reply field changed, compiled like the real one. The
# unchanged guest passes above.
$script = $products | Where-Object Language -ceq 'luau'
$source = Get-Content -LiteralPath "$root/addons/luau/movement/shared/src/addon.luau" -Raw
if ($source -cnotmatch 'steps \+ 1') { 'consumers: the wrong-reply control found no reply field to change' }
else {
    $packageRoot = "$scratch/wrong"
    [void][IO.Directory]::CreateDirectory("$packageRoot/shared/src")
    Set-Content -LiteralPath "$packageRoot/shared/src/addon.luau" -Value ($source -creplace 'steps \+ 1', 'steps + 2') -NoNewline
    $compilerLog = "$scratch/wrong.log"
    Invoke-InWorkspace { Build-ScriptPayload 'luau' "$packageRoot/wrong.luac" } | Out-Host
    Test-Refusal 'a guest with a wrong reply' 'wrong reply' $worker @('--check-addon', $script.Profile, $script.Module, "$packageRoot/wrong.luac")
}
