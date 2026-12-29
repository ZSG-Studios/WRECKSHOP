#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$case='true-order'
$pair=New-TrialTerminalCapture $case $Inputs.CaseDirectory
$paths=$pair.Paths
$pins=$pair.Pins
$rows=$pair.Rows
$result=Invoke-EV47GameplayComparison -Paths $paths -ReviewedSha256 $pins
if($result.Result -cne 'pass' -or ($result.Legs.Leg -join '/') -cne 'impaired/zero' -or
    ($result.Legs.Effects -join '/') -cne '4/5' -or ($result.Legs.SamplesPerRole -join '/') -cne '58/58' -or
    ($result.Legs.CueTick -join '/') -cne '2017/1016' -or ($result.Legs.FinalTick -join '/') -cne '2057/1057'){
    throw 'Observed terminal order paired comparison differs'
}
$mBound=Read-EV47PinnedDocument $paths.Manifest $pins.Manifest 'manifest'
$rBound=Read-EV47PinnedDocument $paths.References $pins.References 'references'
$xBound=Read-EV47PinnedDocument $paths.impaired $pins.impaired 'impaired'
$projectionInputs=Get-EV47ProjectionInputs $mBound.impaired $rBound.impaired $xBound impaired
$projection=Read-RP21GameplayLeg @projectionInputs
$observed=$projection.Readback.Authority.Dispositions
if(($observed.Ordinal -join ',') -cne '2,4,3,0,1,5' -or
    ($observed.Tick -join ',') -cne '2006,2008,2012,2013,2015,2016' -or
    ($observed.SourceSequence -join ',') -cne '37,48,54,62,67,71'){
    throw 'Physical terminal order or native source ordinals differ'
}
foreach($terminal in $observed){
    $collected=$rows[$terminal.CollectRef]
    $callback=$rows[$terminal.CallbackRef]
    if($collected.eventKind -cne 'collected' -or $collected.releaseOrdinal -ne $terminal.Ordinal -or
        $collected.callbackRef -ne $terminal.CallbackRef -or $callback.kind -cne 'host_input_collected' -or
        $collected.sequence -ge $terminal.SourceSequence){
        throw 'Terminal lost its own original Collect and callback'
    }
}
'PASS native terminal order 2,4,3,0,1,5'
