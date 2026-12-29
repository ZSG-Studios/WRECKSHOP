#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    # Under core.autocrlf=true a file converts unless its attributes say -text or eol=lf.
    $converted = @(git -C $root ls-files --eol | Where-Object { $_ -cnotmatch 'attr/(-text|[^\t]*eol=lf)' })
    if ($LASTEXITCODE -or $converted) {
        throw "a clone could change $($converted.Count) files, such as $($converted | Select-Object -First 3)"
    }
}
