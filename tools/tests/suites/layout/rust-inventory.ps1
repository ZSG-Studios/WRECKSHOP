# Source inventory deliberately accepts only the annotations used by the selected module.
function Read-RustInventoryCases([string] $TestSource, [string] $TestIndent, [hashtable] $Source) {
    $expectedPanic = ''
    if ($Source.ExpectedPanic) {
        $expectedPanic = '(?<panic>' + $testIndent + '#\[should_panic\(expected = "(?:[^"\\\r\n]|\\[^\r\n])*"\)\]\r?\n)?'
    }
    $declarations = [regex]::Matches($testSource,
        ('(?m)^' + $testIndent + '#\[test\]\r?\n' + $expectedPanic + $testIndent + 'fn (?<name>\w+)\('))
    $cases = @($declarations | ForEach-Object { "$($Source.Module)::$($_.Groups['name'].Value)" })
    $attributes = [regex]::Matches($testSource, '(?m)^' + $testIndent + '#\s*\[\s*test\s*\]')
    if ($attributes.Count -ne $cases.Count -or
        [regex]::IsMatch($testSource, '(?m)^' + $testIndent + '#\s*\[\s*ignore\b')) {
        throw "$($source.Module) contains an ignored or unrecognized test declaration in $($source.File)."
    }
    if ($Source.ExpectedPanic) {
        $panics = @($declarations | Where-Object { $_.Groups['panic'].Success })
        if ($panics.Count -ne 1 -or $panics[0].Groups['name'].Value -cne $Source.ExpectedPanic) {
            throw "$($Source.Module) expects the panic annotation only on $($Source.ExpectedPanic)."
        }
    }
    $cases
}
