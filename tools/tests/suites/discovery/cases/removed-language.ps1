#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy, $inventory)
    foreach ($id in 'javascript', 'typescript') {
        $path = "addons/$id/movement"
        [void][IO.Directory]::CreateDirectory("$copy/addons/$id")
        Copy-Item -LiteralPath "$copy/$rust" -Destination "$copy/$path" -Recurse
        Edit-File "$copy/$path/addon.toml" 'movement-rust' "movement-$id"
        Edit-File "$copy/$path/addon.toml" 'language = "rust"' "language = `"$id`""
        $record = @($inventory.Packages | Where-Object Id -ceq 'movement-rust')[0].Clone()
        $record.Id = "movement-$id"
        $record.Language = $id
        $record.Path = $path
        $inventory.Packages = @($inventory.Packages) + $record
        foreach ($command in @('check-addon', "movement-$id"), @('list', '-Language', $id)) {
            $output = & pwsh -NoProfile -File "$copy/tools/wreckshop.ps1" @command 2>&1 | Out-String
            $message = if ($command[0] -eq 'list') { "Unknown language '$id'" } else { "unknown addon movement-$id" }
            if (!$LASTEXITCODE -or !$output.Contains($message)) { throw "not refused: $output" }
        }
    }
    Assert-Findings (Compare-Inventory $copy $inventory) @(
        'inventory: unknown language javascript for package movement-javascript'
        'inventory: unknown language typescript for package movement-typescript')
}
