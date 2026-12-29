param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../receipt.ps1"
MustRefuse 'changed frozen annotation under original pin' 'reviewed annotation bytes' {
    $bad=$reviewedInputs.Clone()
    $bad.AnnotationBytes=[byte[]]$annotationBytes.Clone()
    $bad.AnnotationBytes[0]=32
    New-LiveFullDisplayReviewInput $bad
}
