# Keep one behavior per declared file, including compatibility runs that bypass the master.
. "$PSScriptRoot/../suite-registry.ps1"
function Read-BuildSuite([string] $Directory, [string[]] $Expected) {
    $suite = Read-RegisteredSuite $Directory
    if ($Expected -and ($Expected.Count -ne $suite.Cases.Count -or
        $Expected.Where({ $_ -cnotin $suite.Cases.Id }).Count)) {
        throw "Incomplete $($suite.Name) inventory in $Directory/suite.psd1"
    }
    foreach ($row in $suite.Cases) {
        if ($row.File -cne [IO.Path]::GetFullPath("$Directory/cases/$($row.Id).ps1")) {
            throw "Incorrect source for $($suite.Name)/$($row.Id) [$($row.File)]"
        }
    }
    $suite
}

function Get-BuildProgress([string] $Directory, [string] $CaseId) {
    $current = Get-Variable -Name verificationProgress -ValueOnly -ErrorAction Ignore
    if ($current -is [hashtable] -and $current.Root -ceq $Directory -and $current.CaseId -ceq $CaseId) {
        $current
    }
}
