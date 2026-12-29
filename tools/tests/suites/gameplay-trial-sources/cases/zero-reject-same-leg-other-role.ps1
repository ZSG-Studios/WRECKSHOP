#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$zero=$legs.zero; $impaired=$legs.impaired
$case=@{Name='same leg other role';Key='A';Entry=$zero.B;Error='zero A original pin mismatch'}
$files=$zero.Clone()
$files[$case.Key]=$case.Entry
$message=try { $null=New-SH29Leg zero $files; 'accepted' } catch {$_.Exception.Message}
if (!$message.Contains($case.Error)) {throw "$($case.Name) => $message"}
"$($case.Name) => $message"
