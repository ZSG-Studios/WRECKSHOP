#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$zero=$legs.zero; $impaired=$legs.impaired
$case=@{Name='missing authority';Key='Authority';Entry=$null;Error='zero missing closed Authority file or independent SHA256'}
$files=$zero.Clone()
$files[$case.Key]=$case.Entry
$message=try { $null=New-SH29Leg zero $files; 'accepted' } catch {$_.Exception.Message}
if (!$message.Contains($case.Error)) {throw "$($case.Name) => $message"}
"$($case.Name) => $message"
