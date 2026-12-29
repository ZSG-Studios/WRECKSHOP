param([hashtable] $Inputs = @{}, [string] $CaseRoot)

$expectedInputs = @(
    '324 330 take','354 360 right','355 361 right','356 362 right','357 363 right',
    '374 380 left','375 381 left','376 382 left','394 400 right','395 401 right','396 402 right','397 403 right'
)
if ((@(Get-QA46TrialInput 300) -join '|') -cne ($expectedInputs -join '|')) { throw 'Scheduler mismatch' }
'PASS exact-12-targets-ordinary-lead'
