param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'wrong-body' 'Wrong restored event' { $rows[2].contact.bodyId=7 }
