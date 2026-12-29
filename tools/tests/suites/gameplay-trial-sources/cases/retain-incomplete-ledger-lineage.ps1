#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

$local=@{Run=171;Session=172;Process=83;Lines=@(
    'unrelated retained line'
    'client_trial_occurrence event=0 epoch=4 sequence=2 target_tick=1012 formation_ref=1 occurrence_ref=11 kind=original completion_ordinal=Some(1) result=appended'
    'client_trial_source_end segment_tick=1000 mode=authored ledger=observed app_exit_ok=true pf1_closed=Some(true) formations=1 occurrences=1 pending=0 not_appended=0 missing_formations=4 unsubmitted_originals=0 unmatched_rows=0 formation_failures=0 unavailable_pairs=0 unmatched_completions=0 locally_accounted=false'
)}
$read=Read-LiveTrialLocalOccurrenceEvidence $local zero
if ($read.Rows[0].SourceLine -ne 2 -or $read.SourceLine -ne 3 -or $read.Rows[0].OccurrenceRef -ne 11 -or
    $read.Accounted -or $read.Losses -ne 1) { throw 'Lineage or incomplete ledger changed' }
[pscustomobject]@{ Checked='retain-incomplete-ledger-lineage' }
