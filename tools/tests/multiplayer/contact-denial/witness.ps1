#Requires -Version 7.2

function Read-LiveContactDenialWitness([string] $Json) {
    if ([Text.Encoding]::UTF8.GetByteCount($Json) -gt 65536) { throw 'Contact denial witness exceeds size bound' }
    $doc = [Text.Json.JsonDocument]::Parse($Json, [Text.Json.JsonDocumentOptions]@{ MaxDepth=8 })
    try {
        function Assert-ExactObject($Node, [string[]] $Names) {
            if ($Node.ValueKind -ne 'Object') { throw 'Expected contact denial witness object' }
            $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($property in $Node.EnumerateObject()) {
                if ($property.Name -cnotin $Names -or !$seen.Add($property.Name)) { throw 'Unexpected or duplicate witness field' }
            }
            if ($seen.Count -ne $Names.Count) { throw 'Missing witness field' }
        }
        $root = $doc.RootElement
        Assert-ExactObject $root @('SchemaVersion','AnchorTick','BodyId','Authority','Evidence','Cues')
        $authority = $root.GetProperty('Authority')
        $cues = $root.GetProperty('Cues')
        if ($authority.ValueKind -ne 'Array' -or $authority.GetArrayLength() -ne 52 -or
            $cues.ValueKind -ne 'Array' -or $cues.GetArrayLength() -ne 3) {
            throw 'Expected 52 authority rows and three cue rows'
        }
        foreach ($row in $authority.EnumerateArray()) {
            Assert-ExactObject $row @('Tick','BodyId','Owner','Xmm','Ymm','Zmm','Hits','Inside','Edge','EdgeRef')
            foreach ($key in 'Xmm','Ymm','Zmm','Hits') {
                $value = 0
                $field = $row.GetProperty($key)
                if ($field.ValueKind -ne 'Number' -or !$field.TryGetInt32([ref]$value)) {
                    throw "Expected Int32 in authority $key"
                }
            }
        }
        foreach ($row in $cues.EnumerateArray()) {
            Assert-ExactObject $row @('Role','Id','SourceRef','BodyId','BeginRef','CommittedTick')
        }
        Assert-ExactObject ($root.GetProperty('Evidence')) @('DeniedReadRef','RestoredReadRef','CueCoverageRef','DeniedBeginRef','RestoredBeginRef')
    } finally {
        $doc.Dispose()
    }
    $data = ConvertFrom-Json -InputObject $Json -AsHashtable -Depth 8 -ErrorAction Stop
    if ($data.SchemaVersion -isnot [long] -or $data.SchemaVersion -ne 1 -or
        $data.AnchorTick -isnot [long] -or $data.AnchorTick -le 0 -or
        $data.BodyId -isnot [string] -or !$data.BodyId) {
        throw 'Unexpected contact denial witness identity'
    }
    foreach ($row in $data.Authority) {
        foreach ($key in 'Xmm','Ymm','Zmm','Hits') { $row[$key] = [int]$row[$key] }
    }
    [void]$data.Remove('SchemaVersion')
    $data
}
