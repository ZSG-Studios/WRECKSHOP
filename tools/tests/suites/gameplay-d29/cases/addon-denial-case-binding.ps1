param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = 'AddonDenial'
. Initialize-D29Fixture
. Initialize-D29Projection
$missing=$actual.Plan.Clone()
$missing.Remove('D29Exercise')
$missingBytes=Pack-D29Plan $missing
Assert-D29Refusal {Assert-PK39D29Annotation $independent $missingBytes (Get-PK39Sha256 $missingBytes) $case} 'annotation selection differs'
$other=if($case -ceq 'FullDisplay'){'AddonDenial'}else{'FullDisplay'}
Assert-D29Refusal {Assert-PK39D29Annotation $independent $nativePlan $sha $other} 'projection selection differs'
"PASS d29-$case-case-binding"
