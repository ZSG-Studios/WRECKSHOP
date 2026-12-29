# This is an independent synthetic stage, without a real build or hook invocation.
$run = Join-Path $fixture '.data/testing/experiences/movement/multiplayer/2026-12-28_12-00-00-pins-case'
$stageRoot = Join-Path $run 'stage'
$manifestPath = Join-Path $stageRoot 'stage.json'
$module = '.data/exports/addons/rust/movement/addon.wasm'
$roles = [ordered]@{
    client = Join-Path $fixture '.data/build/live/client/wreckshop.exe'
    server = Join-Path $fixture '.data/build/live/server/wreckshop.exe'
    worker = Join-Path $fixture '.data/build/live/server/wreckshop-worker.exe'
}
$programs = foreach ($role in $roles.Keys) {
    Write-Fixture $roles[$role] "fixture-$role"
    @{
        role = $role
        workspacePath = [IO.Path]::GetRelativePath($fixture, $roles[$role]).Replace('\', '/')
        length = (Get-Item -LiteralPath $roles[$role]).Length
        sha256 = (Get-FileHash -LiteralPath $roles[$role]).Hash
    }
}
$blank = @(
    'experiences/blank/experience.toml'
    'experiences/blank/shared/profile.toml'
    'experiences/blank/client/profile.toml'
    'experiences/blank/server/profile.toml'
)
$movement = $blank + @(
    'experiences/movement/experience.toml'
    'experiences/movement/shared/profile.toml'
    'experiences/movement/client/profile.toml'
    'experiences/movement/server/profile.toml'
    'addons/rust/movement/addon.toml'
    'addons/rust/movement/client/profile.toml'
    'addons/rust/movement/server/profile.toml'
    $module
)
$projects = [ordered]@{ blank = $blank; movement = $movement }
$files = foreach ($project in $projects.Keys) {
    foreach ($relative in $projects[$project]) {
        $source = Join-Path $fixture $relative
        Write-Fixture $source "fixture $relative"
        $destination = Join-Path $stageRoot "$project/$relative"
        Write-Fixture $destination "fixture $relative"
        @{
            path = "$project/$relative"; workspacePath = $relative
            length = (Get-Item -LiteralPath $source).Length
            sha256 = (Get-FileHash -LiteralPath $source).Hash
        }
    }
}
$manifest = @{
    schema = 1; subject = 'experiences/movement/multiplayer'; run = '2026-12-28_12-00-00-pins-case'
    roleTarget = 'windows-x64'; projectRoots = @{blank = 'blank'; movement = 'movement'}
    programs = @($programs); files = @($files)
}
Write-Fixture $manifestPath ($manifest | ConvertTo-Json -Depth 6)
$result = Get-LivePinStage $fixture $manifestPath $roles
$movementRoot = Join-Path $stageRoot 'movement'
$baseline = '89E2B32599832E9FD8809F70BE10DE1139DC202DF386463C383955400D1F8699'
