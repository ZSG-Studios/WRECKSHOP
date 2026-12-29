param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'original A terminal missing' 'original A:1 TerminalRef' { $toy.Closure.Lifetime.Children['A:1'].Remove('TerminalRef') }
