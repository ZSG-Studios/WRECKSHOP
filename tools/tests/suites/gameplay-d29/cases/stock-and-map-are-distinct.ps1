param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = 'AddonDenial'
. Initialize-D29Fixture
$wrong=$projectionArgs.Clone()
$wrong.MapBytes=$stockBytes
Assert-D29Refusal {New-PK39D29Projection -Case FullDisplay @wrong} 'SH50 authored D29 map'
$wrong=$projectionArgs.Clone()
$wrong.ScenarioBytes=$mapBytes
Assert-D29Refusal {New-PK39D29Projection -Case FullDisplay @wrong} 'stock first-playable scenario'
'PASS d29-stock-and-map-are-distinct'
