param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Assert-ContactScenarioRefusal 'missing independent QPC domain' 'QpcDomainRef' { $toy.Selection.Remove('QpcDomainRef') }
