# Successful test housekeeping only. Keep case data and failure/retention evidence.
function Assert-FixtureItem([string]$Path,[switch]$File) {
    $full=[IO.Path]::GetFullPath($Path)
    $item=Get-Item -LiteralPath $full -Force
    if($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ($File -and $item.PSIsContainer) -or (!$File -and !$item.PSIsContainer)){throw 'Fixture path is linked or changed'}
    for($dir=[IO.DirectoryInfo]::new((Split-Path -Parent $full));$dir;$dir=$dir.Parent){
        $parent=Get-Item -LiteralPath $dir.FullName -Force
        if(!$parent.PSIsContainer -or $parent.LinkType -or ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Fixture ancestor changed'}
    }
    $item
}
function Register-FixturePayload([string]$Root) {
    $rootItem=Assert-FixtureItem $Root
    if($rootItem.Parent.FullName -ine $fixtureTmp -or
        $rootItem.Name -cnotmatch '\Avalidation-(?:lifecycle|capacity)-synthetic-[a-f0-9]{32}\z'){throw 'Wrong synthetic owner'}
    $files=@(foreach($name in 'fake-xmake.ps1','tools/xmake.ps1','tools/workspace.ps1',
        'tools/windows/validation-lifecycle.ps1','tools/windows/archives.ps1','tools/windows/toolchain.ps1'){
        $file=Assert-FixtureItem (Join-Path $Root $name) -File
        @{name=$name;bytes=$file.Length;ticks=$file.LastWriteTimeUtc.Ticks;sha256=(Get-FileHash -LiteralPath $file.FullName).Hash}
    })
    @{root=$rootItem.FullName;created=$rootItem.CreationTimeUtc.Ticks;files=$files}
}
function Complete-FixturePayload {
    if($fixturePayload.Count -ne 2){Write-Warning 'Synthetic cleanup held: owner records incomplete';return}
    foreach($owner in $fixturePayload){
        $audit=[Collections.Generic.List[object]]::new()
        try{
            $rootItem=Assert-FixtureItem $owner.root
            if($rootItem.Parent.FullName -ine $fixtureTmp -or $rootItem.CreationTimeUtc.Ticks -ne $owner.created){throw 'Synthetic owner changed'}
            if($fixtureJunction -and $fixtureJunction.root -ieq $owner.root){
                # Inspect the junction entry; inspect the sentinel only through its original ordinary path.
                if($fixtureJunction.target -ine (Join-Path $owner.root 'external') -or
                    $fixtureJunction.path -ine (Join-Path $owner.root '.data/tmp/validation-linked/build/excluded/external')){throw 'Wrong recorded junction owner'}
                $target=Assert-FixtureItem $fixtureJunction.target
                $sentinel=Assert-FixtureItem (Join-Path $target.FullName 'sentinel') -File
                $children=@(Get-ChildItem -LiteralPath $target.FullName -Force)
                if($children.Count -ne 1 -or $children[0].Name -cne 'sentinel' -or
                    (Get-FileHash -LiteralPath $sentinel.FullName).Hash -cne $fixtureJunction.sentinelSha256){throw 'Synthetic target or sentinel changed'}
                $null=Assert-FixtureItem (Split-Path -Parent $fixtureJunction.path)
                $entry=Get-Item -LiteralPath $fixtureJunction.path -Force
                if(!$entry.PSIsContainer -or $entry.LinkType -cne 'Junction' -or $entry.CreationTimeUtc.Ticks -ne $fixtureJunction.created -or
                    !($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or @($entry.Target).Count -ne 1 -or
                    [IO.Path]::GetFullPath([string](@($entry.Target)[0])) -ine $target.FullName){throw 'Synthetic junction changed'}
                [IO.Directory]::Delete($entry.FullName,$false)
                if(Test-Path -LiteralPath $entry.FullName){throw 'Junction entry remains'}
                $null=Assert-FixtureItem $target.FullName
                if((Get-FileHash -LiteralPath $sentinel.FullName).Hash -cne $fixtureJunction.sentinelSha256){throw 'Sentinel changed after unlink'}
                $audit.Add(@{path=$fixtureJunction.path;status='junction-entry-unlinked-target-preserved'})
            }
            $markerBytes=[Text.UTF8Encoding]::new($false).GetBytes('called'+[Environment]::NewLine)
            $marker=@{name='bootstrap-called.txt';bytes=$markerBytes.Length;ticks=$null;
                sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($markerBytes))}
            foreach($row in @($owner.files)+@($marker)){
                $path=Join-Path $owner.root $row.name
                if(!(Test-Path -LiteralPath $path)){$audit.Add(@{path=$row.name;status='already-absent'});continue}
                try{
                    $file=Assert-FixtureItem $path -File
                    if($file.Length -ne $row.bytes -or ($row.ticks -and $file.LastWriteTimeUtc.Ticks -ne $row.ticks) -or
                        (Get-FileHash -LiteralPath $path).Hash -cne $row.sha256){throw 'Known payload changed'}
                    [IO.File]::Delete($path)
                    if(Test-Path -LiteralPath $path){throw 'Payload still present'}
                    $audit.Add(@{path=$row.name;status='removed';bytes=$row.bytes;sha256=$row.sha256})
                }catch{$audit.Add(@{path=$row.name;status='held';reason=$_.Exception.Message})}
            }
            foreach($relative in @('','tools','tools/windows')){
                $directory=if($relative){Join-Path $owner.root $relative}else{$owner.root}
                $null=Assert-FixtureItem $directory
                $known=switch($relative){''{@('tools','.data','fixture-cleanup.json')};'tools'{@('windows')};default{@()}}
                if(!$relative -and $fixtureJunction -and $fixtureJunction.root -ieq $owner.root){$known+=@('external')}
                foreach($extra in Get-ChildItem -LiteralPath $directory -Force){
                    if($extra.Name -notin $known){$audit.Add(@{path=$extra.FullName;status='uninspected-retained'})}
                }
            }
            $audit.Add(@{path='.data';status='retained-case-data-diagnostics-provenance'})
            if($fixtureJunction -and $fixtureJunction.root -ieq $owner.root){$audit.Add(@{path='external';status='target-and-sentinel-never-deleted'})}
        }catch{$audit.Add(@{path=$owner.root;status='held';reason=$_.Exception.Message})}
        # Metadata evidence stays outside the retired payload set. No retry or recursive removal.
        $report=Join-Path $owner.root 'fixture-cleanup.json'
        try{
            $rootItem=Assert-FixtureItem $owner.root
            if($rootItem.CreationTimeUtc.Ticks -ne $owner.created){throw 'Owner changed before audit'}
            if(!(Test-Path -LiteralPath $report)){
                $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($audit.ToArray()|ConvertTo-Json -Depth 4))
                $stream=[IO.File]::Open($report,'CreateNew','Write','None')
                try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
            }else{Write-Warning 'Fixture cleanup audit already exists; preserved'}
        }catch{
            Write-Warning 'Fixture cleanup audit held: root unavailable or changed'
            $audit.ToArray()|ConvertTo-Json -Depth 4|Write-Host
        }
        if(@($audit | Where-Object {$_.status -in @('held','uninspected-retained')}).Count){
            Write-Warning "Synthetic cleanup left changed or uninspected items; see $report or captured audit."
        }
        Write-Host "Synthetic payload cleanup recorded at $report; case evidence retained."
    }
}
