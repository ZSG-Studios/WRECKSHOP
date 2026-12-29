@{
    Name = 'native-guests'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'rust-shared-abi-v2'; File = 'cases/rust-shared-abi-v2.ps1' }
        @{ Id = 'c-shared-abi-v2'; File = 'cases/c-shared-abi-v2.ps1' }
        @{ Id = 'cpp-shared-abi-v2'; File = 'cases/cpp-shared-abi-v2.ps1' }
        @{ Id = 'zig-shared-abi-v2'; File = 'cases/zig-shared-abi-v2.ps1' }
        @{ Id = 'odin-shared-abi-v2'; File = 'cases/odin-shared-abi-v2.ps1' }
        @{ Id = 'c3-shared-abi-v2'; File = 'cases/c3-shared-abi-v2.ps1' }
        @{ Id = 'assemblyscript-shared-abi-v2'; File = 'cases/assemblyscript-shared-abi-v2.ps1' }
        @{ Id = 'csharp-shared-abi-v2'; File = 'cases/csharp-shared-abi-v2.ps1' }
        @{ Id = 'luau-shared-abi-v2'; File = 'cases/luau-shared-abi-v2.ps1' }
    )
}
