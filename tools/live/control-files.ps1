#Requires -Version 7.2
# One owned, hidden, finite control-file helper. No native gameplay operation.
function Read-LocalControlFileResponse($Client,[int]$Milliseconds,[long]$Id,[string]$Status) {
    if(!$Client.ReadTask.Wait($Milliseconds)){throw 'Control-file response deadline exceeded'}
    $line=$Client.ReadTask.GetAwaiter().GetResult()
    $shape='\A\{"Version":1,"Id":(?:0|[1-9][0-9]*),"Status":"(?:ready|ok|refused)","Bytes":\[(?:[0-9]+(?:,[0-9]+)*)?\]\}\z'
    if(!$line -or $line -cnotmatch $shape){throw 'Control-file response grammar refused'}
    $frame=ConvertFrom-Json -InputObject $line -ErrorAction Stop
    if(($frame.Id -isnot [long] -and $frame.Id -isnot [int]) -or $frame.Id -ne $Id -or $frame.Status -cne $Status -or $frame.Bytes -isnot [array] -or $frame.Bytes.Count -gt 4096){throw 'Control-file response identity refused'}
    foreach($byte in $frame.Bytes){if(($byte -isnot [long] -and $byte -isnot [int]) -or $byte -lt 0 -or $byte -gt 255){throw 'Control-file response byte refused'}}
    return ,[byte[]]$frame.Bytes
}
function Stop-LocalControlFileChild($Client,[switch]$Abort) {
    if($Client.Closed){if($Client.Uncertain){throw 'Control-file child completion unresolved'};return}
    try {
        if(!$Client.Process.HasExited){
            if($Abort -or $Client.Pending){$Client.Process.Kill($true)}else{$Client.Process.StandardInput.Close()}
            if(!$Client.Process.WaitForExit(2000)){$Client.Process.Kill($true);if(!$Client.Process.WaitForExit(2000)){throw 'Control-file child completion unresolved'}}
        }
        $Client.Uncertain=$false
        if(!$Abort){
            if($Client.Process.ExitCode -ne 0 -or !$Client.ReadTask.Wait(2000) -or $null -ne $Client.ReadTask.GetAwaiter().GetResult() -or !$Client.ErrorTask.Wait(2000) -or $Client.ErrorTask.GetAwaiter().GetResult() -ne 0){throw 'Control-file child terminal output refused'}
        }
    } catch {$Client.Faulted=$true;throw}
    finally {
        if($Client.Process.HasExited){$Client.Closed=$true;$Client.Uncertain=$false;$Client.Process.Dispose()}
        else{$Client.Uncertain=$true}
    }
}
function Open-LocalControlFiles([string]$Directory,[string]$Role,[string]$BackendSource,[string]$WorkerSource,[string]$WorkingDirectory,[hashtable]$Owner=$null) {
    if(!$IsWindows -or $Role -cnotin @('launcher','server') -or ![IO.Path]::IsPathFullyQualified($Directory) -or ![IO.Path]::IsPathFullyQualified($WorkingDirectory)){throw 'Control-file client coordinates refused'}
    if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($BackendSource))) -cne '1763E0DFF1F28CEEC191A34A9AE8A3D9C85CDF4B92F2D895B47F95FF752B9B51'){throw 'Control-file backend identity differs'}
    if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($WorkerSource))) -cne '7FCCC0026B85AB8D79D3DA9B8307D6AB40514C5792B3E0D1A8C3953316A24297'){throw 'Control-file worker identity differs'}
    $source=@"
using System;
using System.IO;
using System.Text;
using System.Threading.Tasks;
namespace __CONTROL_NAMESPACE__ {
 public static class Frames {
  public static async Task<string> Read(Stream stream) {
   byte[] bytes=new byte[32768],one=new byte[1];int count=0;
   while(true){int read=await stream.ReadAsync(one,0,1).ConfigureAwait(false);
    if(read==0){if(count!=0)throw new IOException("Incomplete helper frame");return null;}
    if(one[0]==10)return new UTF8Encoding(false,true).GetString(bytes,0,count);
    if(count==bytes.Length)throw new IOException("Oversized helper frame");bytes[count++]=one[0];}
  }
  public static async Task<int> Drain(Stream stream) {
   byte[] bytes=new byte[1024];int total=0;
   while(true){int count=await stream.ReadAsync(bytes,0,bytes.Length).ConfigureAwait(false);if(count==0)return total;
    total+=count;if(total>4096)throw new IOException("Oversized helper error stream");}
  }
 }
}
"@
    $namespace='Wreckshop.ControlFiles_'+[Guid]::NewGuid().ToString('N')
    $reader=@(Add-Type -TypeDefinition ($source.Replace('__CONTROL_NAMESPACE__',$namespace)) -PassThru|Where-Object FullName -CEQ ($namespace+'.Frames'))
    if($reader.Count -ne 1){throw 'Control-file frame reader unavailable'};$reader=$reader[0]
    $native=Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
    $script='$backendSource = '+"@'`n"+$BackendSource+"`n'@`n"+$WorkerSource+"`nStart-ControlFileWorker -Directory `$env:WRECKSHOP_CONTROL_DIRECTORY -Role `$env:WRECKSHOP_CONTROL_ROLE -BackendSource `$backendSource -InputStream ([Console]::OpenStandardInput()) -OutputStream ([Console]::OpenStandardOutput())"
    $info=[Diagnostics.ProcessStartInfo]::new($native);$info.WorkingDirectory=$WorkingDirectory;$info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.WindowStyle='Hidden';$info.RedirectStandardInput=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
    foreach($argument in @('-NoProfile','-NonInteractive','-Command',$script)){$info.ArgumentList.Add($argument)}
    $info.Environment['WRECKSHOP_CONTROL_DIRECTORY']=$Directory;$info.Environment['WRECKSHOP_CONTROL_ROLE']=$Role
    $process=[Diagnostics.Process]::new();$process.StartInfo=$info
    $client=@{Directory=[IO.Path]::GetFullPath($Directory);Role=$Role;NextId=[long]1;Pending=$false;Faulted=$false;Closed=$false;Uncertain=$true;Process=$process;Reader=$reader;ReadTask=$null;ErrorTask=$null}
    if($null -ne $Owner){
        if($Owner.ContainsKey('controlFiles')){throw 'Control-file owner requires fresh state'}
        $Owner.controlFiles=$client
    }
    $started=$false
    try {
        if(!$process.Start()){throw 'Control-file helper did not start'};$started=$true
        $client.ReadTask=$reader::Read($process.StandardOutput.BaseStream);$client.ErrorTask=$reader::Drain($process.StandardError.BaseStream)
        [byte[]]$ready=Read-LocalControlFileResponse $client 10000 0 'ready'
        if($ready.Length -or $process.HasExited -or $client.ErrorTask.IsFaulted){throw 'Control-file ready refused'}
        $client.ReadTask=$reader::Read($process.StandardOutput.BaseStream);$client.Uncertain=$false
        return $client
    } catch {
        $client.Faulted=$true
        if($started){Stop-LocalControlFileChild $client -Abort}else{$client.Closed=$true;$client.Uncertain=$false;$process.Dispose()}
        throw 'Control-file helper initialization refused'
    }
}
function Invoke-LocalControlFile($Client,[string]$Operation,[int]$Index,[byte[]]$Bytes=@()) {
    if($Client.Closed -or $Client.Faulted -or $Client.Pending -or $Client.Uncertain){throw 'Control-file helper unavailable'}
    $allowed=if($Client.Role -ceq 'launcher'){@('ReadRequest','WriteRequest','ReadReply')}elseif($Client.Role -ceq 'server'){@('ReadRequest','WriteReply')}else{@()}
    if($Operation -cnotin $allowed -or $Index -lt 1 -or $Index -gt 10 -or $Client.NextId -gt 64 -or $Bytes.Length -gt 4096 -or ($Operation.StartsWith('Read',[StringComparison]::Ordinal) -and $Bytes.Length)){throw 'Control-file operation refused'}
    try {
        if($Client.Process.HasExited -or $Client.ReadTask.IsCompleted -or $Client.ErrorTask.IsFaulted){throw 'Unexpected control-file helper output or exit'}
        $Client.Pending=$true;$Client.Uncertain=$true
        $id=$Client.NextId;$Client.NextId++
        $frame=[ordered]@{Version=1;Id=$id;Operation=$Operation;Index=$Index;Bytes=@($Bytes)}
        $encoded=[Text.Encoding]::UTF8.GetBytes(($frame|ConvertTo-Json -Depth 3 -Compress)+"`n")
        $deadline=[Diagnostics.Stopwatch]::StartNew()
        $write=$Client.Process.StandardInput.BaseStream.WriteAsync($encoded,0,$encoded.Length)
        if(!$write.Wait(10000)){throw 'Control-file write deadline exceeded'}
        $remaining=10000-[int]$deadline.ElapsedMilliseconds
        if($remaining -le 0 -or !$Client.Process.StandardInput.BaseStream.FlushAsync().Wait($remaining)){throw 'Control-file flush deadline exceeded'}
        $remaining=10000-[int]$deadline.ElapsedMilliseconds
        if($remaining -le 0){throw 'Control-file response deadline exceeded'}
        [byte[]]$result=Read-LocalControlFileResponse $Client $remaining $id 'ok'
        if($Operation.StartsWith('Write',[StringComparison]::Ordinal) -and $result.Length){throw 'Control-file write output refused'}
        $reader=$Client.Reader;$Client.ReadTask=$reader::Read($Client.Process.StandardOutput.BaseStream)
        $Client.Pending=$false;$Client.Uncertain=$false
        return ,$result
    } catch {
        $Client.Faulted=$true
        Stop-LocalControlFileChild $Client -Abort
        throw 'Control-file operation failed; original evidence preserved'
    }
}
function Close-LocalControlFiles($Client) {
    if(!$Client){return}
    if($Client.Pending -or $Client.Faulted){Stop-LocalControlFileChild $Client -Abort;throw 'Failed control-file helper evidence preserved'}
    Stop-LocalControlFileChild $Client
}
