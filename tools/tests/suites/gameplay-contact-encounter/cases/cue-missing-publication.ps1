param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'missing-publication' 'Expected two publications' { $rows[6].sequence=6;$f.Journal.Rows=$rows[0..4]+@($rows[6]) }
