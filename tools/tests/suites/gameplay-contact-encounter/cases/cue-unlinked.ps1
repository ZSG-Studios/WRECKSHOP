param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'unlinked' 'Expected one Host contact' { $rows[2].contact=$null }
