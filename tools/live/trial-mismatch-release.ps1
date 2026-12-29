#Requires -Version 7.2

# Validate the independent packaging review against the current selected stage.
function Get-LiveReviewedTrialMismatchPin($Release, $Route, $Stage, $Source, [string] $Root) {
    $fields = @('Schema','Commit','SourceSha256','Feature','NormalBefore','Mismatch','NormalAfter')
    if ($Release -isnot [Collections.IDictionary] -or $Release.Count -ne $fields.Count -or
        @($Release.Keys | Where-Object { $_ -cnotin $fields }).Count -or
        $Release.Schema -isnot [long] -or $Release.Schema -ne 1 -or
        $Release.Commit -cne $Source.Commit -or $Release.SourceSha256 -cne $Source.SourceSha256 -or
        $Release.Feature -cne 'gameplay-trial' -or $Route.Feature -cne $Release.Feature -or
        $Route.ProjectSchema -ne 3 -or $Route.MismatchSchema -ne 4) {
        throw 'Reviewed selected role release does not match source and route.'
    }
    $before=$Release.NormalBefore
    $after=$Release.NormalAfter
    $mismatch=$Release.Mismatch
    $roles = @('Role','Features','Path','Length','Sha256','ProjectSchema')
    foreach ($record in $before,$mismatch,$after) {
        if ($record -isnot [Collections.IDictionary] -or $record.Count -ne $roles.Count -or
            @($record.Keys | Where-Object { $_ -cnotin $roles }).Count -or
            $record.ProjectSchema -isnot [long] -or $record.Length -isnot [long] -or $record.Length -le 0 -or
            $record.Sha256 -isnot [string] -or $record.Sha256 -cnotmatch '\A[0-9A-F]{64}\z' -or
            $record.Sha256 -cmatch '\A0{64}\z') {
            throw 'Malformed selected role release record.'
        }
    }
    $normalPath=[IO.Path]::GetRelativePath($Root,$Route.Programs.client).Replace('\','/')
    $mismatchPath=[IO.Path]::GetRelativePath($Root,$Route.MismatchClient).Replace('\','/')
    $normal=@($Stage.Programs | Where-Object Role -CEQ 'client')
    if ($normal.Count -ne 1 -or $normal[0].Path -cne $normalPath -or $normal[0].Sha256 -cne $Stage.ArtifactSha256.client) {
        throw 'Selected stage has no exact normal-client publication.'
    }
    foreach ($record in $before,$after) {
        if ($record.Role -cne 'client' -or $record.Features -cne 'client,gameplay-trial' -or
            $record.ProjectSchema -ne 3 -or $record.Path -cne $normalPath -or
            $record.Length -ne $normal[0].Length -or $record.Sha256 -cne $normal[0].Sha256) {
            throw 'Paired normal client publication before and after mismatch does not match the stage.'
        }
    }
    if ($mismatch.Role -cne 'incompatible-client' -or $mismatch.Features -cne 'test-incompatible-client,gameplay-trial' -or
        $mismatch.ProjectSchema -ne 4 -or $mismatch.Path -cne $mismatchPath -or
        $mismatch.Sha256 -cin @($Stage.ArtifactSha256.Values)) {
        throw 'Mismatch role must be the separate selected schema-4 publication.'
    }
    $mismatch.Sha256
}

function Assert-LiveReviewedTrialMismatchImage($Observed, $Release, [string] $ReviewedSha256) {
    if ($Observed.Sha256 -cne $ReviewedSha256 -or $Observed.Length -ne $Release.Mismatch.Length) {
        throw 'Mismatch publication differs from the independently reviewed role release.'
    }
}

function ConvertFrom-LiveReviewedTrialMismatchRelease([byte[]] $Bytes, [string] $ReviewedSha256) {
    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))
    if ($ReviewedSha256 -cnotmatch '\A[0-9A-Fa-f]{64}\z' -or $digest -cne $ReviewedSha256.ToUpperInvariant()) {
        throw 'Mismatch role release differs from its independently reviewed digest.'
    }
    ConvertFrom-Json -InputObject ([Text.UTF8Encoding]::new($false,$true).GetString($Bytes)) -AsHashtable -ErrorAction Stop
}
