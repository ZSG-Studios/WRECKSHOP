@{
    Name = 'native-rust-worker-trace'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'worker-trace-bounds-widest-reply-and-refuses-oversized-format'; File = 'cases/worker-trace-bounds-widest-reply-and-refuses-oversized-format.ps1' }
        @{ Id = 'worker-trace-preserves-fault-shape-and-drop-footer'; File = 'cases/worker-trace-preserves-fault-shape-and-drop-footer.ps1' }
        @{ Id = 'worker-trace-preserves-write-error-and-skips-footer'; File = 'cases/worker-trace-preserves-write-error-and-skips-footer.ps1' }
        @{ Id = 'worker-trace-short-write-leaves-no-suffix-or-footer'; File = 'cases/worker-trace-short-write-leaves-no-suffix-or-footer.ps1' }
        @{ Id = 'worker-trace-writes-each-exact-row-in-one-call'; File = 'cases/worker-trace-writes-each-exact-row-in-one-call.ps1' }
    )
}
