#Requires -Version 7.2
# Isolated data-only cases. No stage helper, Git writes, product or hook launches.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../../live/pins.ps1')
$workspace = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '../../..')).FullName
if ($null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    . "$PSScriptRoot/fixture-slot.ps1"
    $fixture = Get-FixtureScratch 'test-live-fixtures' 'pins'
} else {
    $fixture = Join-Path $workspace ".data/testing/live-pins-cases/$([Guid]::NewGuid().ToString('N'))"
}
[void][IO.Directory]::CreateDirectory($fixture)

function Write-Fixture([string] $Path, [string] $Text) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    [IO.File]::WriteAllText($Path, $Text)
}

function Assert-PinFailure([string] $Message, [scriptblock] $Action) {
    try { & $Action | Out-Null }
    catch {
        if ($_.Exception.Message.Contains($Message)) { return }
        throw
    }
    throw "Expected refusal: $Message"
}

Write-Fixture (Join-Path $fixture 'game/a.rs') 'a'
Write-Fixture (Join-Path $fixture 'game/b.rs') 'b'
$status = "?? game/b.rs$([char]0) M game/a.rs$([char]0)"
$rows = @(Get-LivePinSourceRows $fixture $status)
if ($rows.Count -ne 2 -or $rows[0].Path -cne 'game/a.rs' -or $rows[0].Status -cne ' M' -or
    $rows[0].Sha256 -cne 'CA978112CA1BBDCAFAC231B39A23DC4DA786EFF8147C4E72B9807785AFEE48BB' -or
    $rows[1].Path -cne 'game/b.rs' -or $rows[1].Status -cne '??' -or
    $rows[1].Sha256 -cne '3E23E8160039594A33894F6564E1B1348BBD7A0088D42C4ACB73EEAED59C009D') {
    throw 'Modified and untracked identities did not match frozen fixtures.'
}
Assert-PinFailure 'Incomplete NUL-delimited' { Get-LivePinSourceRows $fixture ' M game/a.rs' }
Assert-PinFailure 'Missing, conflicted or unsupported' { Get-LivePinSourceRows $fixture " D game/a.rs$([char]0)" }
Assert-PinFailure 'Cannot find path' { Get-LivePinSourceRows $fixture "?? game/missing.rs$([char]0)" }
$revision = '0123456789abcdef0123456789abcdef01234567'
$reviewed = 'A' * 64
Assert-LivePinSource @{Commit = $revision; SourceSha256 = $reviewed} $revision $reviewed
Assert-PinFailure 'differ from the reviewed source capture' {
    Assert-LivePinSource @{Commit = $revision; SourceSha256 = ('B' * 64)} $revision $reviewed
}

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
if ($result.Files.Count -ne 16 -or $result.Programs.Count -ne 3 -or
    $result.ArtifactSha256.module -cne (Get-FileHash -LiteralPath (Join-Path $fixture $module)).Hash) {
    throw 'Complete stage did not produce exact role and module identities.'
}

# Frozen vectors assembled independently from the NET4 byte recipe with
# explicit little-endian fields. The 59 Hz vector changes only the tick field.
$baseline = '89E2B32599832E9FD8809F70BE10DE1139DC202DF386463C383955400D1F8699'
$tick59 = '9E8F37B5A3FB0E3F2D06FFC3A841297C87312645761AB7A276A7E137B085C77B'
$oneByte = [ordered]@{
    'experiences/movement/experience.toml' = '731E375C3D9B9F228532BC10012643DF6BA9AB39D8B7A899DF0C598F50CF1999'
    'experiences/movement/shared/profile.toml' = '917EF57D87E74B8D58587DA174B95BF08723F3AA2101DCB7910A802D9906DE4A'
    'experiences/movement/client/profile.toml' = '5AA89BAF9C9EDDA0CC6724349B89DB6CF65F00E3FCE7223CC7E6BA35FA3484DC'
    'experiences/movement/server/profile.toml' = '8DFF688A1ED1F1F6C1045FEA9477CF1C5A97660B7F6B9EBA9DB9B369A9849115'
    'addons/rust/movement/addon.toml' = 'AB1871ADAB71BBA2FE116C92C41B842C449D51DFE41097A7E119C9DC4BBD74CA'
    'addons/rust/movement/client/profile.toml' = '94688BA4B864EAD82C8327E53713DE3EC5BE7978FC07499E2433B02F68BA3751'
    'addons/rust/movement/server/profile.toml' = '7F31DC0984A431E491C98DC9184B7695A1BF37C2664D1AC927B269C9B0F72A35'
    '.data/exports/addons/rust/movement/addon.wasm' = '16C7C1641B130CDEE67D97D03C0C237796F4B65B9E01A4BB2ACC3905B11576F2'
}
if ($result.ProjectIdentity.Schema -ne 1 -or $result.ProjectIdentity.TickHz -ne 60) {
    throw 'Unexpected movement identity schema or tick rate.'
}
Assert-LiveProjectIdentity $result.ProjectIdentity $baseline
Assert-PinFailure 'differs from the reviewed protocol SHA-256' {
    Assert-LiveProjectIdentity $result.ProjectIdentity $tick59
}
$movementRoot = Join-Path $stageRoot 'movement'
$schema2 = 'AB46051E766345B6205ED2A9D3FEB37F6CC4C7961348AE29E565315EE8389995'
$diagnostic = Get-LiveProjectIdentity -MovementRoot $movementRoot -VerifiedFiles $result.Files -Schema 2
if ($diagnostic.Schema -ne 2 -or $diagnostic.TickHz -ne 60) {
    throw 'Unexpected diagnostic movement schema or tick rate.'
}
Assert-LiveProjectIdentity $diagnostic $schema2
Assert-PinFailure 'requires verified stage files' {
    Get-LiveProjectIdentity -MovementRoot $movementRoot -Schema 2
}
Assert-PinFailure 'Schema' {
    Get-LiveProjectIdentity -MovementRoot $movementRoot -VerifiedFiles $result.Files -Schema 3
}
$pinCommand = Get-Command (Join-Path $PSScriptRoot '../../live/pins.ps1')
if ($pinCommand.Parameters.ContainsKey('Schema')) {
    throw 'The public pin script must not accept diagnostic schema selection.'
}
foreach ($row in $files) {
    $file = Join-Path $stageRoot $row.path
    $original = [IO.File]::ReadAllBytes($file)
    $changed = [byte[]] $original.Clone()
    $changed[0] = $changed[0] -bxor 1
    try {
        [IO.File]::WriteAllBytes($file, $changed)
        Assert-PinFailure 'Staged input differs' { Get-LivePinStage $fixture $manifestPath $roles }
        $identity = Get-LiveProjectIdentity $movementRoot
        $expected = if ($row.path.StartsWith('movement/') -and $oneByte.Contains($row.workspacePath)) {
            Assert-PinFailure 'changed after verification' {
                Get-LiveProjectIdentity -MovementRoot $movementRoot -VerifiedFiles $result.Files -Schema 2
            }
            $oneByte[$row.workspacePath]
        } else {
            $baseline
        }
        Assert-LiveProjectIdentity $identity $expected
    } finally {
        [IO.File]::WriteAllBytes($file, $original)
    }
}

$definition = Join-Path $movementRoot 'experiences/movement/experience.toml'
$original = [IO.File]::ReadAllBytes($definition)
try {
    # Raw UTF-8 BOM, non-ASCII character, and CRLF are all retained.
    [IO.File]::WriteAllBytes($definition, [byte[]]@(0xEF, 0xBB, 0xBF, 0xE2, 0x98, 0x83, 0x0D, 0x0A))
    Assert-LiveProjectIdentity (Get-LiveProjectIdentity $movementRoot) '6BC915D248821D8C4E1ABDD8C2BCEFC4BD609886A31E6C78D5EA96F2BA383C11'
} finally {
    [IO.File]::WriteAllBytes($definition, $original)
}

$pinFile = Join-Path $fixture 'review.pins.psd1'
Write-Fixture $pinFile (Format-LivePinData ([ordered]@{
    Commit = $revision; SourceInputs = @($rows); ArtifactSha256 = $result.ArtifactSha256
    Text = "doesn't execute"; Empty = @()
}))
$loaded = Import-PowerShellDataFile -LiteralPath $pinFile
if ($loaded.SourceInputs.Count -ne 2 -or $loaded.ArtifactSha256.client -cne $result.ArtifactSha256.client -or
    $loaded.Empty.Count -ne 0 -or $loaded.Text -cne "doesn't execute") {
    throw 'Pin data did not import in the consumer format.'
}

Write-Fixture $roles.client 'changed client'
Assert-PinFailure 'Built client artifact differs' { Get-LivePinStage $fixture $manifestPath $roles }
Write-Fixture $roles.client 'fixture-client'
$moduleCopy = Join-Path $stageRoot "movement/$module"
Write-Fixture $moduleCopy 'changed module'
Assert-PinFailure 'Staged input differs' { Get-LivePinStage $fixture $manifestPath $roles }
Write-Fixture $moduleCopy "fixture $module"
Write-Fixture (Join-Path $stageRoot 'blank/extra.txt') 'unexpected'
Assert-PinFailure 'Unexpected staged contents' { Get-LivePinStage $fixture $manifestPath $roles }
"Live pin fixture cases passed: $fixture"

