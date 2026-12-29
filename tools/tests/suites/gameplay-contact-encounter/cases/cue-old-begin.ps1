param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'old-begin' 'Wrong restored event' { $rows[2].contact.beginTick=1063 }
