#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../../multiplayer/impairment.ps1"

function Assert-Equal([string] $Actual, [string] $Expected, [string] $Case) {
    if ($Actual -cne $Expected) { throw "$Case expected '$Expected', observed '$Actual'" }
}

function Format-Deliveries($Rows) {
    ($Rows | ForEach-Object { "$($_.EventId)@$($_.DeliveryTick)/$($_.Copy)" }) -join ' '
}

function Get-CombinedImpairmentOptions {
    @{
        LatencyTicks = 2; JitterTicks = 2; ReorderDelayTicks = 5; LossPer10000 = 6800
        DuplicatePer10000 = 5000; ReorderPer10000 = 3000
    }
}

function Assert-ImpairmentVector($Result, [string] $Schedule, [string] $Counts) {
    Assert-Equal (Format-Deliveries $Result.Deliveries) $Schedule 'delivery schedule'
    $c = $Result.Counts
    Assert-Equal "$($c.Inputs)/$($c.Dropped)/$($c.Duplicates)/$($c.ReorderDelays)/$($c.OutOfOrderOriginals)/$($c.Deliveries)" $Counts 'counters'
    Assert-Equal ($Result.InputIds -join ',') 'e0,e1,e2,e3,e4' 'input order'
    Assert-Equal ($Result.Decisions.EventId -join ',') 'e0,e1,e2,e3,e4' 'decision order'
}
