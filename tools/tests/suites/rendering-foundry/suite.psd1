@{
    Name = 'rendering-foundry'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'installed-missing-parent'; File = 'cases/installed-missing-parent.ps1' }
        @{ Id = 'installed-material-warning'; File = 'cases/installed-material-warning.ps1' }
        @{ Id = 'installed-scene-restoration'; File = 'cases/installed-scene-restoration.ps1' }
        @{ Id = 'installed-prop-geometry'; File = 'cases/installed-prop-geometry.ps1' }
        @{ Id = 'installed-prop-textures'; File = 'cases/installed-prop-textures.ps1' }
        @{ Id = 'installed-prop-clips'; File = 'cases/installed-prop-clips.ps1' }
        @{ Id = 'installed-interrupted-export'; File = 'cases/installed-interrupted-export.ps1' }
        @{ Id = 'installed-rig-skin'; File = 'cases/installed-rig-skin.ps1' }
        @{ Id = 'installed-rig-travel'; File = 'cases/installed-rig-travel.ps1' }
        @{ Id = 'source-wheel-chock'; File = 'cases/source-wheel-chock.ps1' }
        @{ Id = 'source-lever-rig'; File = 'cases/source-lever-rig.ps1' }
        @{ Id = 'source-invalid-unit-scale'; File = 'cases/source-invalid-unit-scale.ps1' }
    )
}
