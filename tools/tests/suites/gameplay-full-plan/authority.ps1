$traceAst=[Management.Automation.Language.Parser]::ParseFile("$tools/live/trace.ps1",[ref]$null,[ref]$null)
$authoritySwitch=$traceAst.Find({param($node)
    $node -is [Management.Automation.Language.SwitchStatementAst] -and
    $node.Extent.Text.Contains("throw 'Unknown authority observation kind'")
},$true)
$readAuthorityRow=[scriptblock]::Create($authoritySwitch.Extent.Text)
$f=New-DisplaySettingsFixture
$row=$f.Journal.Rows[0]
