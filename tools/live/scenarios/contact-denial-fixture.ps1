# Public data only. No setup, acquisition of role identities or activation.
function Resolve-LiveContactDenialFixture($Digest,$VectorBytes,$Context,$Original) {
    $expected='2C32DB2D3B2A470E2C0C2B80F50B1FE94730DC5F424DB4ECC7E69ADF902A6C10'
    if ($Digest -isnot [string] -or !$expected.Equals($Digest) -or $VectorBytes -isnot [byte[]] -or
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($VectorBytes)) -cne $expected) {
        throw 'ContactDenial authored vector differs.'
    }
    if ($Context -isnot [Collections.IDictionary] -or $Context.mode -isnot [string] -or
        $Context.mode -cne 'ContactDenial' -or $Context.runId -isnot [string] -or
        $Context.runId -cnotmatch '\A[A-Za-z0-9_-]{1,128}\z' -or
        $Context.identity -isnot [long] -or $Context.identity -le 0 -or
        $Context.processSeed -isnot [long] -or $Context.processSeed -le 0 -or
        $Context.processSeed -eq [long]::MaxValue -or $Context.children -isnot [Collections.IList] -or
        $Context.children.Count -ne 0) { throw 'Original ContactDenial context unavailable.' }
    $refs='StartupRef','OwnerReleaseRef','SlotReviewRef','QpcDomainRef'
    $numbers='Run','Session','HostProcess','PlayerA','PlayerB'
    if ($Original -isnot [Collections.IDictionary] -or $Original.Count -ne 10 -or
        $Original.RunId -isnot [string] -or $Original.RunId -cne $Context.runId) {
        throw 'Original fixture binding differs.'
    }
    $selection=[ordered]@{Mode='ContactDenial';Addon='movement-rust';VectorSha256=$expected;RunId=$Original.RunId}
    foreach ($key in $numbers) {
        if ($Original[$key] -isnot [long] -or $Original[$key] -le 0) { throw "Invalid original $key." }
        $selection[$key]=$Original[$key]
    }
    if ($selection.Run -ne $Context.identity -or $selection.Session -ne $Context.identity -or
        $selection.HostProcess -ne ($Context.processSeed+1L) -or $selection.PlayerA -eq $selection.PlayerB) {
        throw 'Original run, Host allocation or player pair differs.'
    }
    foreach ($key in $refs) {
        if ($Original[$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($Original[$key])) { throw "Missing original $key." }
        $selection[$key]=$Original[$key]
    }
    ([ordered]@{Selection=$selection.AsReadOnly()}).AsReadOnly()
}
