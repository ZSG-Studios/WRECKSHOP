. "$PSScriptRoot/../fixture.ps1" -Capacity
# The late link target belongs to this case, independent of traversal-order cases.
Set-Content -LiteralPath "$f/.data/original-a" 'linked'
foreach ($change in 'no-peer','peer','released','existing-file','new-root') {
    & {
        . "$f/tools/windows/validation-lifecycle.ps1"
        $testRoot=Join-Path "$f/.data" "change-$change"
        $leaf="$testRoot/.data/tmp/bf0/.data/build/nested"
        [void][IO.Directory]::CreateDirectory($leaf)
        $l=Get-SlotLifecycleRoot $testRoot
        $mine=Scope 'checking' 'checking-job' 'empty'
        $peer=Scope 'incoming' 'other-job' 'empty'
        if ($change -ceq 'released') {
            Write-SlotRecord "$l/incoming.ticket.json" @{
                slot='incoming'; job='other-job'; peak=1024; floor=512; phase='empty'; scopeSha=$peer
            }
            [void][IO.Directory]::CreateDirectory("$testRoot/.data/tmp/validation-incoming/build")
        }
        if ($change -ceq 'existing-file') { Set-Content -LiteralPath "$leaf/plain" 'ordinary' }
        $acquire=${function:Open-SlotAdmission}
        function Open-SlotAdmission($Ledger) {
            if ($change -ceq 'peer') {
                Write-SlotRecord "$Ledger/incoming.ticket.json" @{
                    slot='incoming'; job='other-job'; peak=1024; floor=512; phase='empty'; scopeSha=$peer
                }
            }
            if ($change -ceq 'released') {
                Write-SlotRecord "$Ledger/incoming.finished.json" @{slot='incoming';job='other-job';status='finished'}
            } elseif ($change -ceq 'existing-file') {
                [void](New-Item -ItemType HardLink -Path "$testRoot/outside" -Target "$leaf/plain")
            } elseif ($change -ceq 'new-root') {
                [void][IO.Directory]::CreateDirectory("$testRoot/.data/tmp/validation-added/build")
            } else {
                [void](New-Item -ItemType HardLink -Path "$leaf/late.bin" -Target "$f/.data/original-a")
            }
            & $acquire $Ledger
        }
        try {
            Register-SlotLifecycle $testRoot 'checking' 'checking-job' 1024 512 'empty' $mine
            throw 'Stale inventory was accepted'
        } catch {
            if ($_.Exception.Message -notlike 'Unresolved engine build locations before admission*') { throw }
        }
        if (Test-Path -LiteralPath "$l/checking.ticket.json") { throw 'Stale writer left a ticket' }
    }
}
'PASS late links with and without a peer, new and released roots and changed link count all refuse publication'
