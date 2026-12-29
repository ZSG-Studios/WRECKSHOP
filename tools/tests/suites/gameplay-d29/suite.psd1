@{
    Name = 'gameplay-d29'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id='full-display-exact-projection'; File='cases/full-display-exact-projection.ps1' }
        @{ Id='full-display-case-binding'; File='cases/full-display-case-binding.ps1' }
        @{ Id='addon-denial-exact-projection'; File='cases/addon-denial-exact-projection.ps1' }
        @{ Id='addon-denial-case-binding'; File='cases/addon-denial-case-binding.ps1' }
        @{ Id='stock-and-map-are-distinct'; File='cases/stock-and-map-are-distinct.ps1' }
    )
}
