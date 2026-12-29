param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'duplicate-host' 'Expected one Host cue' { $f.Journal.Rows+=@{sequence=8;kind='committedCue';tick=1103;id=51} }
