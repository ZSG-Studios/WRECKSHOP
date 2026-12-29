@{
    Name = 'native-world'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'g1-runtime-graph'; File = 'cases/g1-runtime-graph.ps1' }
        @{ Id = 'n3-forbidden-game-packages'; File = 'cases/n3-forbidden-game-packages.ps1' }
        @{ Id = 'w01-child-pose-follows-its-parent'; File = 'cases/w01-child-pose-follows-its-parent.ps1' }
        @{ Id = 'w02-rotated-parent-turns-forward-to-negative-x'; File = 'cases/w02-rotated-parent-turns-forward-to-negative-x.ps1' }
        @{ Id = 'w03-cycle-changes-nothing'; File = 'cases/w03-cycle-changes-nothing.ps1' }
        @{ Id = 'w04-self-parent-changes-nothing'; File = 'cases/w04-self-parent-changes-nothing.ps1' }
        @{ Id = 'w05-detach-before-any-update-keeps-the-world-pose'; File = 'cases/w05-detach-before-any-update-keeps-the-world-pose.ps1' }
        @{ Id = 'w06-detach-keeps-position-and-rotation'; File = 'cases/w06-detach-keeps-position-and-rotation.ps1' }
        @{ Id = 'w07-destroying-a-parent-is-refused'; File = 'cases/w07-destroying-a-parent-is-refused.ps1' }
        @{ Id = 'w08-destroyed-slot-is-reused-with-a-new-generation'; File = 'cases/w08-destroyed-slot-is-reused-with-a-new-generation.ps1' }
        @{ Id = 'w09-old-handle-is-refused-by-every-operation'; File = 'cases/w09-old-handle-is-refused-by-every-operation.ps1' }
        @{ Id = 'w10-each-wrong-field-is-named'; File = 'cases/w10-each-wrong-field-is-named.ps1' }
        @{ Id = 'w11-invalid-create-adds-nothing'; File = 'cases/w11-invalid-create-adds-nothing.ps1' }
        @{ Id = 'w12-snapshot-holds-only-live-objects'; File = 'cases/w12-snapshot-holds-only-live-objects.ps1' }
        @{ Id = 'w13-restore-uses-a-new-epoch'; File = 'cases/w13-restore-uses-a-new-epoch.ps1' }
        @{ Id = 'w14-invalid-snapshot-is-refused'; File = 'cases/w14-invalid-snapshot-is-refused.ps1' }
        @{ Id = 'w15-first-difference-names-the-line'; File = 'cases/w15-first-difference-names-the-line.ps1' }
        @{ Id = 'w16-last-generation-retires-its-slot'; File = 'cases/w16-last-generation-retires-its-slot.ps1' }
        @{ Id = 'w17-shutdown-joins-threads-and-drops-the-world-once'; File = 'cases/w17-shutdown-joins-threads-and-drops-the-world-once.ps1' }
        @{ Id = 'w18-detach-from-a-zero-scale-parent-is-refused'; File = 'cases/w18-detach-from-a-zero-scale-parent-is-refused.ps1' }
        @{ Id = 'w19-detach-that-overflows-is-refused'; File = 'cases/w19-detach-that-overflows-is-refused.ps1' }
        @{ Id = 'w20-detach-without-a-parent-is-refused'; File = 'cases/w20-detach-without-a-parent-is-refused.ps1' }
        @{ Id = 'w21-invalid-move-changes-nothing'; File = 'cases/w21-invalid-move-changes-nothing.ps1' }
        @{ Id = 'w22-reparent-event-names-child-and-parent'; File = 'cases/w22-reparent-event-names-child-and-parent.ps1' }
        @{ Id = 'w23-detach-of-a-sheared-pose-is-refused'; File = 'cases/w23-detach-of-a-sheared-pose-is-refused.ps1' }
        @{ Id = 'w24-detach-from-an-unequal-scale-keeps-an-unsheared-pose'; File = 'cases/w24-detach-from-an-unequal-scale-keeps-an-unsheared-pose.ps1' }
        @{ Id = 'p1-one-worker-ascending'; File = 'cases/p1-one-worker-ascending.ps1' }
        @{ Id = 'p2-one-worker-descending'; File = 'cases/p2-one-worker-descending.ps1' }
        @{ Id = 'p3-four-workers-ascending'; File = 'cases/p3-four-workers-ascending.ps1' }
        @{ Id = 'p4-four-workers-descending'; File = 'cases/p4-four-workers-descending.ps1' }
        @{ Id = 'm1-probe-process-isolation'; File = 'cases/m1-probe-process-isolation.ps1' }
        @{ Id = 'n1-reject-completion-order'; File = 'cases/n1-reject-completion-order.ps1' }
        @{ Id = 'n2-reject-wrong-pose'; File = 'cases/n2-reject-wrong-pose.ps1' }
        @{ Id = 'n4-detect-ordering-timeout'; File = 'cases/n4-detect-ordering-timeout.ps1' }
        @{ Id = 'n5-receipt-controls'; File = 'cases/n5-receipt-controls.ps1' }
    )
}
