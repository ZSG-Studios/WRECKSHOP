# Pure closure arbitration for the public PF65 edge shape.
# The owner retains the first forwarded Terminal/Drain records for this role.
# Consistent revisits produce no replacement edge or source reference.
function Test-ContactDenialClosureBinding($First, $Current) {
    if ($First -isnot [Collections.IDictionary] -or $Current -isnot [Collections.IDictionary]) { return $false }
    foreach ($name in 'Role','RunId','CaptureRef') {
        $left=$First[$name]; $right=$Current[$name]
        if ($left -isnot [string] -or [string]::IsNullOrWhiteSpace($left) -or
            $right -isnot [string] -or $left -cne $right) { return $false }
    }
    foreach ($name in 'Run','Session','ProcessId') {
        $left=$First[$name]; $right=$Current[$name]
        if ($left -isnot [long] -or $left -le 0 -or $right -isnot [long] -or $left -ne $right) { return $false }
    }
    foreach ($name in 'Supervisor','NativeSelf','SessionOwner','Process','NativeChild',
        'StdoutSource','StdoutDestination','StderrSource','StderrDestination','StdoutPump','StderrPump') {
        $left=$First[$name]; $right=$Current[$name]
        if ($null -eq $left -or $left -is [ValueType] -or $left -is [string] -or $left -is [array] -or
            ![object]::ReferenceEquals($left,$right)) { return $false }
    }
    $true
}

function Resolve-ContactDenialClosureEdge($Current, $FirstTerminal, $FirstDrain) {
    if (!(Test-ContactDenialClosureBinding $Current $Current) -or
        $Current.Role -cnotin @('Host','A:1','B:1') -or
        $Current.Kind -isnot [string] -or $Current.Kind -cnotin @('Terminal','Drain') -or
        $Current.TerminalObserved -isnot [bool] -or !$Current.TerminalObserved) {
        return 'Unavailable'
    }
    if (($null -ne $FirstTerminal -and
        ($FirstTerminal.Kind -isnot [string] -or $FirstTerminal.Kind -cne 'Terminal' -or
        !(Test-ContactDenialClosureBinding $FirstTerminal $Current))) -or
        ($null -ne $FirstDrain -and ($null -eq $FirstTerminal -or
        $FirstDrain.Kind -isnot [string] -or $FirstDrain.Kind -cne 'Drain' -or
        !(Test-ContactDenialClosureBinding $FirstDrain $Current)))) {
        return 'Unavailable'
    }
    if ($Current.Kind -ceq 'Terminal') {
        if ($Current.ExitCode -isnot [int]) { return 'Unavailable' }
        if ($null -eq $FirstTerminal) { return 'ForwardFirst' }
        if ($FirstTerminal.ExitCode -isnot [int] -or $Current.ExitCode -ne $FirstTerminal.ExitCode) {
            return 'Unavailable'
        }
        return 'ConsistentRevisit'
    }

    if ($null -eq $FirstTerminal -or $Current.DrainObserved -isnot [bool] -or !$Current.DrainObserved) {
        return 'Unavailable'
    }
    if ($null -eq $FirstDrain) { return 'ForwardFirst' }
    'ConsistentRevisit'
}
