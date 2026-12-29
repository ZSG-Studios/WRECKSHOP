param([hashtable] $Inputs = @{}, [string] $CaseRoot)

Refuse-Presenter absent-script-B 'Incomplete or unexpected presenter fields.' {$pb.binding.Remove('script_sha256')}
