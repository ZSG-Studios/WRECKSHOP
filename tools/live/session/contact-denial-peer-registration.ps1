function Test-LivePublicGameIdentityNumber($Value) {
    ($Value -is [int] -or $Value -is [long] -or $Value -is [uint64]) -and $Value -ge 0
}
# Project ONLY original, independently retained public game occurrences.
# The normal owner/reader supplies true raw SourceRef values; none are generated.
function Get-LiveContactDenialObservedRegistration {
 param($Original,$ClientHeader,[object[]]$ClientRows,$HostHeader,[object[]]$NativeSlotRows)
 if($Original -isnot [Collections.IDictionary] -or $Original.Participant -cnotin @('A:1','B:1') -or
    !(Test-ContactDenialSlotInteger $Original.Attempt) -or $Original.Attempt -ne 1 -or !(Test-ContactDenialScalarText $Original.Participant) -or $Original.Process -isnot [long] -or $Original.Process -le 0 -or
    $Original.Process -eq $Original.HostProcess -or
    $Original.Run -isnot [long] -or $Original.Session -isnot [long] -or $Original.HostProcess -isnot [long]){throw 'Original capture association unavailable'}
 foreach($header in @($ClientHeader,$HostHeader)){
    if(!(Test-ContactDenialScalarText $header.kind)){throw 'Original header kind malformed'}
    foreach($field in 'schemaVersion','runId','sessionId','process'){
        if(!(Test-ContactDenialSlotInteger $header[$field])){throw 'Original header identity malformed'}
    }
 }
 foreach($ref in 'RunId','SlotReviewRef'){
    if(!(Test-ContactDenialScalarText $Original[$ref])){throw 'Original capture source unavailable'}
 }
 if($ClientHeader.kind -cne 'capture' -or $ClientHeader.schemaVersion -ne 1 -or !(Test-ContactDenialScalarText $ClientHeader.role) -or $ClientHeader.role -cne 'client' -or
    $ClientHeader.runId -ne $Original.Run -or $ClientHeader.sessionId -ne $Original.Session -or $ClientHeader.process -ne $Original.Process -or
    $HostHeader.kind -cne 'authorityCapture' -or $HostHeader.schemaVersion -ne 1 -or
    $HostHeader.runId -ne $Original.Run -or $HostHeader.sessionId -ne $Original.Session -or $HostHeader.process -ne $Original.HostProcess){throw 'Original capture headers differ'}
 foreach($event in $ClientRows){
    if(!(Test-ContactDenialScalarText $event.Row.kind) -or $event.Row.kind -ceq 'gap'){throw 'Original client occurrence prefix unavailable'}
 }
 foreach($event in $NativeSlotRows){
    if(!(Test-ContactDenialScalarText $event.Row.kind) -or $event.Row.kind -cne 'gamePlayerSlot' -or !(Test-LivePublicGameIdentityNumber $event.Row.remoteId)){throw 'Original native public identity unavailable'}
 }
 $events=@($ClientRows|Where-Object {$_.Row.kind -ceq 'gamePeerConnected'})
 if(@($ClientRows|Where-Object {$_.Row.kind -ceq 'gamePeerAmbiguous'}).Count -or $events.Count -ne 1){throw 'Original committed client identity unavailable or reused'}
 $client=$events[0]
 foreach($field in 'sequence','elapsedNs','localEntity','localId'){
    if(!(Test-LivePublicGameIdentityNumber $client.Row[$field])){throw 'Original public client identity malformed'}
 }
 if($client.Row.sequence -eq 0 -or !(Test-ContactDenialScalarText $client.SourceRef)){throw 'Original client occurrence unavailable'}
 if(!(Test-ContactDenialScalarText $Original.ClientCaptureRef) -or
    !(Test-ContactDenialScalarText $client.CaptureRef) -or
    $client.CaptureRef -cne $Original.ClientCaptureRef -or $client.CaptureRef -ieq $client.SourceRef){
    throw 'Original independently retained client capture unavailable or substituted'
 }
 # Both values are actual public PeerId::Netcode components. Never role/player IDs.
 $matches=@($NativeSlotRows|Where-Object {$_.Row.kind -ceq 'gamePlayerSlot' -and
    (Test-LivePublicGameIdentityNumber $_.Row.remoteId) -and [uint64]$_.Row.remoteId -eq [uint64]$client.Row.localId})
 if($matches.Count -ne 1){throw 'Original native peer association is absent or reused'}
 $slot=$matches[0]
 foreach($field in 'sequence','peer','player','epoch','slot','tick'){
    if(!(Test-ContactDenialSlotInteger $slot.Row[$field])){throw 'Original native slot occurrence malformed'}
 }
 if($slot.Row.sequence -eq 0 -or !(Test-ContactDenialScalarText $slot.SourceRef) -or
    $slot.SourceRef -ieq $client.SourceRef){throw 'Original occurrence references absent or aliased'}
 # SlotSequence/Tick come from this actual retained native occurrence, not the
 # later comparison candidate, role expectation, nearest tick or a copied claim.
 [ordered]@{
    RunId=$Original.RunId;Participant=$Original.Participant;Process=$Original.Process
    Peer=[uint64]$slot.Row.peer;Player=[uint64]$slot.Row.player;Epoch=[uint64]$slot.Row.epoch
    SlotReviewRef=$Original.SlotReviewRef;SlotWitnessRef=$slot.SourceRef
    SlotSequence=[uint64]$slot.Row.sequence;SlotTick=[uint64]$slot.Row.tick
    ScriptSha256=$Original.ScriptSha256
    ClientCaptureRef=$client.CaptureRef;ConnectedRef=$client.SourceRef
    ConnectedSequence=[uint64]$client.Row.sequence;ConnectedElapsedNs=[uint64]$client.Row.elapsedNs
    ConnectedLocalEntity=[uint64]$client.Row.localEntity;ConnectedLocalId=[uint64]$client.Row.localId
 }
}