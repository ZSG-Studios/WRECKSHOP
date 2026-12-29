param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'duplicate' 'Duplicate delivery' { $b.Rows+=@{kind='client_cue';epoch=2;line=11;tick=1103;id='51'} }
