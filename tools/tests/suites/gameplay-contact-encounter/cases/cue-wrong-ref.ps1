param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactCueRefusal 'wrong-ref' 'Wrong physical attribution' { $f.Authority[43].EdgeRef='authority:1' }
