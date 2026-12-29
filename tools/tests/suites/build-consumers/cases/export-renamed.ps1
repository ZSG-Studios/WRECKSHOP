param($copy, $list)
foreach ($file in $sources) {
    if ($file -cmatch '^(markdowns|documents|tools/tests)/|\.md$') { continue }
    $text = [string](Get-Content -LiteralPath "$copy/$file" -Raw)
    if ($text.Contains('wreck_managed_ticks')) {
        Set-Content -LiteralPath "$copy/$file" -Value $text.Replace('wreck_managed_ticks', 'wreck_managed_tocks') -NoNewline
    }
}
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: unlisted export wreck_managed_tocks'
    'consumers: shim export managed_ticks is gone from sdk/runtimes/dotnet/reactor.c'
    'consumers: worker vectors: managed counters is gone from game/runtime/addon-worker/src/check.rs'
    'consumers: listed export not in source: wreck_managed_ticks')
