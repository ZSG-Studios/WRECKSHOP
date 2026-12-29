# Fixed control-file operations for explicitly enabled development sessions.
function Read-ControlFileFrame([IO.Stream]$Stream) {
    $buffer=[IO.MemoryStream]::new()
    try {
        while ($true) {
            $value=$Stream.ReadByte()
            if ($value -lt 0) {
                if ($buffer.Length) { throw 'Incomplete control-file frame' }
                return $null
            }
            if ($value -eq 10) { break }
            if ($buffer.Length -ge 32768) { throw 'Oversized control-file frame' }
            $buffer.WriteByte([byte]$value)
        }
        $utf8=[Text.UTF8Encoding]::new($false,$true)
        return $utf8.GetString($buffer.ToArray())
    } finally { $buffer.Dispose() }
}
function ConvertFrom-ControlFileFrame([string]$Line) {
    # One compact, closed, ordered schema prevents duplicate JSON fields from
    # being collapsed by Windows PowerShell's JSON parser. No paths in frames.
    $shape='\A\{"Version":1,"Id":[1-9][0-9]*,"Operation":"(?:ReadRequest|WriteRequest|ReadReply|WriteReply)","Index":[1-9][0-9]*,"Bytes":\[(?:[0-9]+(?:,[0-9]+)*)?\]\}\z'
    if (!$Line -or $Line.Length -gt 32768 -or $Line -cnotmatch $shape) { throw 'Control-file grammar refused' }
    ConvertFrom-Json -InputObject $Line -ErrorAction Stop
}
function Get-ControlFileRequest($Frame,$Context) {
    $fields=@('Version','Id','Operation','Index','Bytes')
    if (!$Frame -or @(Compare-Object $fields @($Frame.psobject.Properties.Name) -CaseSensitive).Count) { throw 'Control-file fields refused' }
    foreach ($number in @($Frame.Version,$Frame.Id,$Frame.Index)) {
        if ($number -isnot [int] -and $number -isnot [long]) { throw 'Control-file integer refused' }
    }
    if ($Frame.Version -ne 1 -or $Frame.Id -ne $Context.NextId -or $Frame.Id -le 0 -or $Frame.Id -gt 64 -or
        $Frame.Index -lt 1 -or $Frame.Index -gt 10 -or $Frame.Bytes -isnot [array] -or $Frame.Bytes.Count -gt 4096) { throw 'Control-file bounds refused' }
    $allowed=if($Context.Role -ceq 'launcher'){@('ReadRequest','WriteRequest','ReadReply')}elseif($Context.Role -ceq 'server'){@('ReadRequest','WriteReply')}else{throw 'Control-file role refused'}
    if ($Frame.Operation -isnot [string] -or $Frame.Operation -cnotin $allowed) { throw 'Control-file direction refused' }
    $write=$Frame.Operation.StartsWith('Write',[StringComparison]::Ordinal)
    if (!$write -and $Frame.Bytes.Count) { throw 'Read payload refused' }
    foreach ($value in $Frame.Bytes) {
        if (($value -isnot [int] -and $value -isnot [long] -and $value -isnot [byte]) -or $value -lt 0 -or $value -gt 255) { throw 'Control-file byte refused' }
    }
    $suffix=if($Frame.Operation.EndsWith('Request',[StringComparison]::Ordinal)){'request'}else{'reply'}
    [pscustomobject]@{Id=[long]$Frame.Id; Path=(Join-Path $Context.Directory ("control-$($Frame.Index).$suffix")); Mode=if($write){'write'}else{'read'}; Bytes=[byte[]]$Frame.Bytes}
}
function Assert-ControlFilePath([string]$Path,[bool]$Write) {
    if ((![IO.Path]::IsPathRooted($Path) -or [IO.Path]::GetFullPath($Path) -cne $Path) -or $Path -match '(^|[\\/])\.\.?([\\/]|$)') { throw 'Control-file path refused' }
    $chain=[Collections.Generic.List[string]]::new()
    for($part=$Path;$part;$part=[IO.Path]::GetDirectoryName($part)){$chain.Add($part)}
    for($index=$chain.Count-1;$index -ge 0;$index--){
        if($Write -and $index -eq 0 -and !(Test-Path -LiteralPath $chain[$index])){continue}
        $item=Get-Item -LiteralPath $chain[$index] -Force -ErrorAction Stop
        if($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Linked control-file path refused'}
    }
}
function Invoke-ControlFileBackend($Request,[scriptblock]$Backend) {
    Assert-ControlFilePath $Request.Path ($Request.Mode -ceq 'write')
    $requestInput=[IO.MemoryStream]::new($Request.Bytes,$false)
    $requestOutput=[IO.MemoryStream]::new()
    $priorPath=$env:WRECKSHOP_PRIVATE_PATH;$priorMode=$env:WRECKSHOP_PRIVATE_MODE
    try {
        $env:WRECKSHOP_PRIVATE_PATH=$Request.Path;$env:WRECKSHOP_PRIVATE_MODE=$Request.Mode
        # The pinned existing ACL backend runs in a child scope; only its two
        # Console stream expressions are bound to this frame's bounded buffers.
        $null=& $Backend
        if($requestOutput.Length -gt 4096 -or ($Request.Mode -ceq 'write' -and $requestOutput.Length)){throw 'Control-file output refused'}
        return ,$requestOutput.ToArray()
    } finally {
        $env:WRECKSHOP_PRIVATE_PATH=$priorPath;$env:WRECKSHOP_PRIVATE_MODE=$priorMode
        [Array]::Clear($Request.Bytes,0,$Request.Bytes.Length)
        [Array]::Clear($requestOutput.GetBuffer(),0,$requestOutput.Capacity)
        $requestInput.Dispose();$requestOutput.Dispose()
    }
}
function Write-ControlFileFrame([IO.Stream]$Stream,$Frame) {
    $encoded=[Text.Encoding]::UTF8.GetBytes(([ordered]@{Version=$Frame.Version;Id=$Frame.Id;Status=$Frame.Status;Bytes=@($Frame.Bytes)}|ConvertTo-Json -Depth 4 -Compress)+"`n")
    if($encoded.Length -gt 32769){throw 'Oversized control-file response'}
    $Stream.Write($encoded,0,$encoded.Length);$Stream.Flush()
}
function Start-ControlFileWorker([string]$Directory,[string]$Role,[string]$BackendSource,[IO.Stream]$InputStream,[IO.Stream]$OutputStream) {
    $ErrorActionPreference='Stop'
    if($Role -cnotin @('launcher','server') -or (![IO.Path]::IsPathRooted($Directory) -or [IO.Path]::GetFullPath($Directory) -cne $Directory) -or
        $Directory -match '(^|[\\/])\.\.?([\\/]|$)'){throw 'Control-file initialization refused'}
    Assert-ControlFilePath $Directory $false
    if(!(Get-Item -LiteralPath $Directory -Force).PSIsContainer){throw 'Control-file directory refused'}
    $digest=[Security.Cryptography.SHA256]::Create()
    try{$hash=([BitConverter]::ToString($digest.ComputeHash([Text.Encoding]::UTF8.GetBytes($BackendSource)))).Replace('-','')}finally{$digest.Dispose()}
    if($hash -cne '1763E0DFF1F28CEEC191A34A9AE8A3D9C85CDF4B92F2D895B47F95FF752B9B51'){throw 'Control-file backend differs'}
    foreach($expression in @('[Console]::OpenStandardInput()','[Console]::OpenStandardOutput()')){
        if(([regex]::Matches($BackendSource,[regex]::Escape($expression))).Count -ne 1){throw 'Backend stream binding ambiguous'}
    }
    $backend=[scriptblock]::Create($BackendSource.Replace('[Console]::OpenStandardInput()','$requestInput').Replace('[Console]::OpenStandardOutput()','$requestOutput'))
    $tokens=$null;$errors=$null
    $syntax=[Management.Automation.Language.Parser]::ParseInput($BackendSource,[ref]$tokens,[ref]$errors)
    $checks=@($syntax.FindAll({param($node)$node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Check-Private'},$true))
    if($errors.Count -or $checks.Count -ne 1){throw 'Backend ownership guard ambiguous'}
    . ([scriptblock]::Create($checks[0].Extent.Text))
    $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
    Check-Private $Directory
    $context=@{Role=$Role;Directory=[IO.Path]::GetFullPath($Directory);NextId=[long]1}
    # Ready has no file payload and does not admit or execute a native control.
    Write-ControlFileFrame $OutputStream @{Version=1;Id=0;Status='ready';Bytes=@()}
    while($true){
        $line=Read-ControlFileFrame $InputStream
        if($null -eq $line){return}
        $id=$context.NextId
        try {
            $frame=ConvertFrom-ControlFileFrame $line
            $request=Get-ControlFileRequest $frame $context
            $context.NextId++
            [byte[]]$bytes=Invoke-ControlFileBackend $request $backend
            try {Write-ControlFileFrame $OutputStream @{Version=1;Id=$request.Id;Status='ok';Bytes=@($bytes)}}finally{[Array]::Clear($bytes,0,$bytes.Length)}
        } catch {
            Write-ControlFileFrame $OutputStream @{Version=1;Id=$id;Status='refused';Bytes=@()}
            throw 'Control-file operation refused; helper closed'
        }
    }
}
