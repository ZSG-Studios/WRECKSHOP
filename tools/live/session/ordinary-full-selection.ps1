# Source-only startup DATA producer. No IO, child start, hook operation or acceptance.
function New-LiveOrdinaryFullStartupData {
 param([Collections.IDictionary]$Context,[Collections.IDictionary]$Pins,[Collections.IDictionary]$ExplicitSetup)
 if(!$ExplicitSetup){return $null}
 if(($ExplicitSetup.SchemaVersion -isnot [int] -and $ExplicitSetup.SchemaVersion -isnot [long]) -or $ExplicitSetup.Count -ne 3 -or @($ExplicitSetup.Keys|Where-Object{$_ -cnotin 'SchemaVersion','Kind','ScenarioSha256'}).Count -or $ExplicitSetup.SchemaVersion -ne 1 -or $ExplicitSetup.Kind -cne 'SupervisedOrdinaryFull' -or $Context.mode -cne 'Full' -or $ExplicitSetup.ScenarioSha256 -cne $Pins.ScenarioSha256 -or $Pins.ScenarioSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $Pins.ScenarioSha256 -ceq ('0'*64)){throw 'Explicit original reviewed Full setup differs'}
 if($Context.runId -isnot [string] -or $Context.runId -cnotmatch '\A\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}(?:_\d{2,})?-s1-full\d+\z' -or $Context.identity -isnot [long] -or $Context.identity -le 0 -or $Context.processSeed -isnot [long] -or $Context.processSeed -lt 0){throw 'Original Full run/capture setup unavailable'}
 $next=[decimal]$Context.processSeed+[decimal]$Context.children.Count+1
 if($next -le 0 -or $next -gt [long]::MaxValue){throw 'Original Host capture identity overflow'}
 # The original Start-LiveRole assigns this same diagnostic identity. The final
 # child hook below checks the actual assigned value before any native start.
 $hostIdentity=[long]$next
 $selection=[ordered]@{Mode='Full';ScenarioSha256=$Pins.ScenarioSha256;Run=$Context.identity;Session=$Context.identity;HostProcess=$hostIdentity}
 $wire=[ordered]@{schema=1;kind='SupervisedOrdinaryFull';run_label=$Context.runId;run=$Context.identity;session=$Context.identity;host=$hostIdentity;scenario_sha256=$Pins.ScenarioSha256}
 $native=$wire|ConvertTo-Json -Compress -Depth 4
 if([Text.Encoding]::UTF8.GetByteCount($native) -gt 2048){throw 'Full selection field exceeds bound'}
 [ordered]@{Selection=$selection;NativeField=$native;Kind='SupervisedOrdinaryFull'}
}
