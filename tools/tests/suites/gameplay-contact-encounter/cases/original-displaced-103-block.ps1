param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactEncounterRefusal 'displaced-103-block' 'Restored cue publication does not precede the \+103 lane commit' {
    $v=$b.Journal.Rows
    $b.Journal.Rows=@(Reset-EncounterOrdinals ($v[0..43]+$v[48..55]+$v[44..47]+@($v[56])))
}
