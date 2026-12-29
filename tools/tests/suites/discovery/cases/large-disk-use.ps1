#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    # A sampler that saw 5 GiB go. PowerShell once bound Max to Int32 and threw above 2 GiB.
    # The low is under any real free space, so what the disk does during the run cannot count.
    @'
function Start-DiskSampler([string] $Path) {
    $volume = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Path))
    return @{ State = @{ volume = $volume; start = [long]5GB; low = [long]0; stop = $false } }
}
'@ | Add-Content -LiteralPath "$copy/tools/runs.ps1"
    $run = Invoke-Launcher $copy 'workspace/test' 'test'
    if ($run.Exit -or $run.Receipt.result -cne 'pass' -or $run.Receipt.peakVolumeBytesAdded -lt 4GB) {
        throw "no sound receipt: $(Format-Run $run)"
    }
}
