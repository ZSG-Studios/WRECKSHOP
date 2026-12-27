# One catalog drives the CLI, build selection and worker profiles.
@{
    Targets = @(
        @{ Id = 'rust';           Name = 'Rust';           Profile = 'direct';  Tool = 'rustc' }
        @{ Id = 'c';              Name = 'C';              Profile = 'direct';  Tool = 'WASI Clang' }
        @{ Id = 'cpp';            Name = 'C++';            Profile = 'direct';  Tool = 'WASI Clang++' }
        @{ Id = 'zig';            Name = 'Zig';            Profile = 'direct';  Tool = 'Zig' }
        @{ Id = 'odin';           Name = 'Odin';           Profile = 'direct';  Tool = 'Odin' }
        @{ Id = 'c3';             Name = 'C3';             Profile = 'direct';  Tool = 'c3c' }
        @{ Id = 'assemblyscript'; Name = 'AssemblyScript'; Profile = 'direct';  Tool = 'asc' }
        @{ Id = 'csharp';         Name = 'C#'; Alias = 'cs';             Profile = 'dotnet';  Tool = '.NET 11'; File = 'addon.egpnet' }
        @{ Id = 'luau';           Name = 'Luau';           Profile = 'luau';    Tool = 'luau-compile'; File = 'addon.luac' }
        @{ Id = 'javascript';     Name = 'JavaScript'; Alias = 'js';     Profile = 'quickjs'; Tool = 'JavaScript source'; File = 'addon.js' }
        @{ Id = 'typescript';     Name = 'TypeScript'; Alias = 'ts';     Profile = 'quickjs'; Tool = 'tsc'; File = 'addon.js' }
    )
}
