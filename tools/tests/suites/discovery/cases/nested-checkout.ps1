#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    $xmake = $toolPackages.xmake.Directory
    if (!(Test-Path -LiteralPath (Join-Path $paths.xmake $toolPackages.xmake.Probe) -PathType Leaf)) {
        throw 'Missing Xmake in the selected data root. Run tools/xmake.ps1 once.'
    }
    $inner = "$copy/inner"
    [void][IO.Directory]::CreateDirectory($inner)
    Copy-Item -LiteralPath "$copy/tools", "$copy/xmake.lua" -Destination $inner -Recurse
    foreach ($tree in $copy, $inner) {
        $name = if ($tree -ceq $inner) { 'INNER' } else { 'OUTER' }
        Edit-File "$tree/tools/addons/catalog.psd1" "Name = 'C#';" "Name = '$name';"
        # A layout run only has to write its receipt here.
        foreach ($stub in 'layout', 'discovery') { Set-Content -LiteralPath "$tree/tools/tests/$stub.ps1" -Value '' }
        [void][IO.Directory]::CreateDirectory("$tree/.data/tools/$xmake")
        Copy-Item -Path "$($paths.xmake)/*" -Destination "$tree/.data/tools/$xmake" -Recurse -Force
        Set-Content -LiteralPath "$tree/.gitignore" -Value '/.data/', '/inner/'
        git -C $tree init --quiet
        git -C $tree add --all 2>$null
        git -C $tree -c user.name=control -c user.email=control@example.invalid commit --quiet -m $name
        if ($LASTEXITCODE) { throw "git commit failed in $name" }
    }
    # Called from the outer folder, the inner launcher must still work on the inner checkout.
    Push-Location -LiteralPath $copy
    try {
        $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" list 2>&1 | Out-String
        if ($LASTEXITCODE -or $output -cnotmatch 'INNER' -or $output -cmatch 'OUTER') { throw "ran another checkout: $output" }
        $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" layout 2>&1 | Out-String
        $receipt = Get-ChildItem -LiteralPath "$inner/.data/validation" -Recurse -Filter result.json -ErrorAction SilentlyContinue |
            Select-Object -First 1 | Get-Content -Raw | ConvertFrom-Json
        if ($receipt.source.commit -cne (git -C $inner rev-parse HEAD)) { throw "receipt names another commit: $output" }
        $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" -P $copy list 2>&1 | Out-String
        if (!$LASTEXITCODE -or $output -cnotmatch 'This launcher chooses the project folder') { throw "project override accepted: $output" }
        Rename-Item -LiteralPath "$inner/.git" -NewName 'no-git'
        $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" layout 2>&1 | Out-String
        if (!$LASTEXITCODE -or $output -cnotmatch 'is not the top of a Git checkout') { throw "borrowed a commit: $output" }
        Rename-Item -LiteralPath "$inner/xmake.lua" -NewName 'no-xmake.lua'
        $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" list 2>&1 | Out-String
        if (!$LASTEXITCODE -or $output -cnotmatch 'Xmake would use project folder') { throw "used a parent project: $output" }
    } finally { Pop-Location }
}
