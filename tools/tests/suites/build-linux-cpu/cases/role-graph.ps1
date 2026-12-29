. "$root/tools/live/graph.ps1"
$arguments = @('tree', '--locked', '--offline', '-p', 'wreckshop', '--target', $target,
    '--edges', 'normal,build', '--prefix', 'depth', '--format', '{p}|{f}', '--color', 'never')
$server = New-HeadlessProcess $cargo ($arguments + $roleFlags)
$client = New-HeadlessProcess $cargo $arguments
$server.RedirectStandardOutput = $true
$client.RedirectStandardOutput = $true
$serverGraph = @(Invoke-LinuxCpuProcess $server 'Linux server Cargo tree')
$clientGraph = @(Invoke-LinuxCpuProcess $client 'Linux client control Cargo tree')
$graph = [ordered]@{ target = $target; server = $serverGraph; clientControlGraph = $clientGraph }
try {
    $result = Assert-LiveRoleGraphs $root $serverGraph $clientGraph
    $graph.clientControl = $result.ClientControl
    $graph.typeOnly = $result.TypeOnly
} finally {
    $graph | ConvertTo-Json -Depth 4
}
