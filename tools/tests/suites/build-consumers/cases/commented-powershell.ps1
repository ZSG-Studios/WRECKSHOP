param($copy, $list)
$source = "$copy/probe.ps1"
$hidden = '$a = $x[0]#gone1', '$b = "x"#gone2', '$c = 1 +#gone3', '&#gone4', 'f', '"$(1 <#gone5#>)"'
Set-Content -LiteralPath $source -Value ($hidden + '$d = ''#kept1''', '$e = "#kept2"', 'a#kept3')
$code = Get-Code $source
if ($code -cmatch 'gone') { throw "a comment still counts: $code" }
foreach ($text in 'kept1', 'kept2', 'kept3') { if (!$code.Contains($text)) { throw "code was removed: $text" } }
