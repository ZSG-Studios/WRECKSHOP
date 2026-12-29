param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'epoch' 'Recipient order or epoch' { $b.Rows[2].epoch=1 }
