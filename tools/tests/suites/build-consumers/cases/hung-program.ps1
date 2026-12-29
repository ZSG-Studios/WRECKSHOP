param($copy, $list)
$shell = (Get-Process -Id $PID).Path
$found = @(Test-Refusal 'x' 'bad tag' $shell @('-NoProfile', '-c', 'Start-Sleep 60') 3)
if ($found.Count -ne 1 -or $found[0] -cnotmatch '^consumers: x failed for another reason: .*did not finish within 3 seconds') {
    throw "a hung program gave: $found"
}
# The built checks start no program outside that limit.
$checked = @("$copy/tools/tests/consumers-built.ps1") + @(
    Get-ChildItem -LiteralPath "$copy/tools/tests/suites/build-consumers-built" -Filter '*.ps1' -File -Recurse |
        ForEach-Object FullName
)
$direct = Select-String -LiteralPath $checked -Pattern '&\s+\$(worker|program|tool)\b'
if ($direct) { throw "consumers-built calls a program without a limit: $($direct.Line)" }
