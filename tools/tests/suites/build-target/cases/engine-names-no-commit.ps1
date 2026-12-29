param($copy)
# A main checkout, a worktree inside it and a clone elsewhere, each with its own tools and engine.
$scripts = 'engine/wasmtime/crates/cache', 'engine/wasmtime/cranelift/codegen'
Edit-Tooling "$copy/main" 'tools/cargo.ps1' 'throw' 'throw'
foreach ($folder in $scripts) { Add-File "$copy/main/$folder/build.rs" 'fn main() {}' }
Add-File "$copy/main/.gitignore" '.data/'
Invoke-Git "$copy/main" init -q
Invoke-Git "$copy/main" add -A
Invoke-Git "$copy/main" commit -q -m control
Invoke-Git "$copy/main" worktree add -q --detach "$copy/main/.data/tmp/tree"
Invoke-Git "$copy/main" clone -q "$copy/main" "$copy/clone"
$commit = git -C "$copy/main" rev-parse HEAD
foreach ($tree in "$copy/main", "$copy/main/.data/tmp/tree", "$copy/clone") {
    # An edited and a new engine file, so the hash has all three kinds to cover.
    Add-File "$tree/$($scripts[0])/build.rs" 'fn main() { }'
    Add-File "$tree/engine/new.rs"
    $ask = "@(git -C '$tree' rev-parse HEAD) + @('$($scripts -join "', '")' | ForEach-Object { `"`$(git -C ('$tree/' + `$_) rev-parse HEAD 2>`$null)|`$LASTEXITCODE`" }) + @(Get-TreeIdentity '$tree' engine)"
    $answers = @(pwsh -NoProfile -Command "`$env:GIT_CEILING_DIRECTORIES = 'C:/planted'; . '$tree/tools/discovery.ps1'; . '$tree/tools/workspace.ps1'
        $ask; Invoke-InWorkspace { $ask }; `$env:GIT_CEILING_DIRECTORIES")
    $hash = $answers[3]
    if ($hash -notmatch '^[0-9A-F]{64}$') { throw "$answers" }
    # Outside the workspace both scripts find the commit. Inside, neither does, and the hash is the same.
    Assert-Findings ($answers -join ' ') "$commit $commit|0 $commit|0 $hash $commit |128 |128 $hash C:/planted"
}
