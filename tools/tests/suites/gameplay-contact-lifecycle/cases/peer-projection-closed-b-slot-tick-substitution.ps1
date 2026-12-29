param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal peer-projection 'closed B slot tick substitution' 'slot witness occurrence differs for B:1' { $f.Rows[1].tick=696L;Close-ToyFromPeers $f $early }
