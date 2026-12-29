param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactProjectionRefusal slot-projection 'wrong loaded script' 'exact script binding' { $f.Registration.A.ScriptSha256='A'*64;Get-ToyPassiveFromSlot $f }
