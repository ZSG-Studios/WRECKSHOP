param([hashtable] $State)

# Managed queries run after the exchange totals. Only the final marker covers them.
$terminal = 'PASS  ABI v2 movement, permissions, malformed inputs and recovery'
$output = @($State.Lines -cmatch '\S')
if ($output.Count -lt 3 -or $output[-3] -cnotmatch '^CASES ' -or $output[-2] -cne $State.Totals -or
    $output[-1] -cne $terminal -or @($output -ceq $terminal).Count -ne 1) {
    "results: $($State.Guest) lacks one terminal worker pass after totals"
}
