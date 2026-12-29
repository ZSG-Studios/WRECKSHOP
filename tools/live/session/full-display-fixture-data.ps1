# Pure authored game data packer only: no file IO, role action or acceptance.
function New-Db99FullDisplayFixtureData {
 param([Collections.IDictionary]$Expected,[Collections.IDictionary]$Admission,
       [Collections.IDictionary]$AnchorSource,[long]$AnchorLeadTicks,[string]$ScenarioSha256)
 $ErrorActionPreference='Stop'
 if($ScenarioSha256 -cnotmatch '\A[0-9A-F]{64}\z' -or $ScenarioSha256 -ceq ('0'*64)){throw 'Reviewed original scenario digest unavailable'}
 if($Expected.Count -ne 7 -or @($Expected.Keys|Where-Object{$_ -cnotin 'run','session','host','viewer_b','anchor','fences','trigger_ticks'}).Count){throw 'Explicit Full expected data required'}
 foreach($s in 'run','session'){if($Expected[$s] -isnot [string] -or $Expected[$s].Length -notin 1..128 -or $Expected[$s] -match '[\r\n\x00]'){throw 'Invalid public scope'}}
 foreach($n in 'host','viewer_b','anchor'){if($Expected[$n] -isnot [long] -or $Expected[$n] -le 0){throw 'Invalid expected integer'}}
 if($Admission.Count -ne 5 -or @($Admission.Keys|Where-Object{$_ -cnotin 'sequence','tick','peer','epoch','player'}).Count){throw 'Original admission locator shape differs'}
 foreach($n in 'sequence','tick','peer','epoch','player'){if($Admission[$n] -isnot [long] -or $Admission[$n] -le 0){throw 'Missing original admission locator'}}
 if($AnchorSource.Count -ne 2 -or @($AnchorSource.Keys|Where-Object{$_ -cnotin 'sequence','tick'}).Count){throw 'Original commit locator shape differs'}
 foreach($n in 'sequence','tick'){if($AnchorSource[$n] -isnot [long] -or $AnchorSource[$n] -le 0){throw 'Missing original commit locator'}}
 if($AnchorLeadTicks -lt 2700 -or [decimal]$AnchorSource.tick+$AnchorLeadTicks -ne $Expected.anchor -or $Admission.player -ne $Expected.viewer_b -or [decimal]$Admission.tick -ge [decimal]$Expected.anchor+1214){throw 'Original source/B/base binding differs'}
 if($Expected.fences.Count -ne 3 -or $Expected.trigger_ticks.Count -ne 3){throw 'Three original transitions required'}
 for($i=0;$i -lt 3;$i++) {if($Expected.fences[$i] -isnot [long] -or $Expected.trigger_ticks[$i] -isnot [long] -or [decimal]$Expected.fences[$i] -ne [decimal]$Expected.anchor+@(1280,1360,1440)[$i] -or [decimal]$Expected.trigger_ticks[$i] -ne [decimal]$Expected.anchor+@(1240,1320,1400)[$i]){throw 'Original wakes/fences differ'}}
 $settings=[ordered]@{};foreach($n in 'run','session','host','viewer_b','anchor','fences','trigger_ticks'){$settings[$n]=$Expected[$n]}
 $data=[ordered]@{schema=1;mode='Full';scenario_sha256=$ScenarioSha256;expected=$settings;admission=$Admission;anchor_source=$AnchorSource;anchor_lead_ticks=$AnchorLeadTicks}
 $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($data|ConvertTo-Json -Depth 8 -Compress))
 if($bytes.Length -gt 4096){throw 'Full fixture envelope exceeds fixed bound'}
 @{Bytes=$bytes;Sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes));Classification='AuthoredRequestOnly'}
}


# ST38's public mapping is request data. This converts its names once without
# introducing any accepted value or native outcome.
function Convert-Db99FullDisplayApplicationRequest {
 param([Collections.IDictionary]$ApplicationRequest,[string]$ReviewedScenarioSha256)
 if($ApplicationRequest.Count -ne 7 -or @($ApplicationRequest.Keys|Where-Object{$_ -cnotin 'schemaVersion','mode','scenarioSha256','expected','admission','anchorSource','anchorLeadTicks'}).Count -or $ApplicationRequest.schemaVersion -ne 1 -or $ApplicationRequest.mode -cne 'Full' -or $ApplicationRequest.scenarioSha256 -cne $ReviewedScenarioSha256){throw 'Original Full request schema or reviewed scenario differs'}
 New-Db99FullDisplayFixtureData -Expected $ApplicationRequest.expected -Admission $ApplicationRequest.admission -AnchorSource $ApplicationRequest.anchorSource -AnchorLeadTicks $ApplicationRequest.anchorLeadTicks -ScenarioSha256 $ReviewedScenarioSha256
}
