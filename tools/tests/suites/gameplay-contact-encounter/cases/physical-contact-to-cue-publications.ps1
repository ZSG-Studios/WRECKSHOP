param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$f=New-ContactPhysicalFixture
$physical=Convert-LiveContactPhysicalAuthority -Binding $f.Binding -Journal $f.Journal
$f.Authority=$physical.Authority
$projection=Read-ContactCueProjection @f
if($physical.Authority.Count -ne 52 -or $physical.Authority[4].EdgeRef -cne 'authority:5' -or
   ($projection.Cues.BeginRef -join ',') -cne 'authority:44,authority:44,authority:44' -or
   $projection.ContactSequence -ne 45 -or $projection.Cues[0].SourceRef -cne 'authority:46' -or
   $projection.Deliveries.A.PublishSequence -ne 47 -or $projection.Deliveries.B.PublishSequence -ne 48 -or
   $projection.GuestVerdict -cne 'Missing-Daybreak'){throw 'Physical/cue interop differs'}
'PASS PH39 52 rows, restored edge 44, contact 45, cue 46, publications 47/48, lane 49, no guest evidence'
