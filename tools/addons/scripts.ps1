# Compile the official interpreter sources to WASI Preview 1 reactors.
function Build-ScriptRuntime([string] $Runtime, [string] $OutputPath) {
    $flags = @(
        '--target=wasm32-wasip1', '-mexec-model=reactor', '-O3', '-DNDEBUG', '-fno-math-errno',
        '-mexception-handling', '-mllvm', '-wasm-enable-sjlj', '-mllvm', '-wasm-use-legacy-eh=false',
        '-Wl,--gc-sections,--strip-all,--export-memory,--stack-first,--max-memory=4194304',
        '-Wl,--export=wreck_buffer,--export=wreck_load,--export=wreck_exchange'
    )
    if ($Runtime -eq 'quickjs') {
        $qjs = $paths.quickjs
        $version = (Get-Content -LiteralPath "$qjs/VERSION" -Raw).Trim()
        if ($version -notmatch '^\d{4}-\d{2}-\d{2}(-\d+)?$') { throw 'Invalid QuickJS version' }
        Set-Content -LiteralPath config.h -Encoding ascii -Value ('#define CONFIG_VERSION "' + $version + '"')
        $flags += @(
            '-std=gnu11', '-D_GNU_SOURCE', '-D__EMSCRIPTEN__', '-DCONFIG_STACK_CHECK',
            '-include', 'config.h', "-I$qjs", '-ffunction-sections', '-fdata-sections',
            '-Wl,-z,stack-size=131072'
        )
        $sources = foreach ($name in 'quickjs.c','libregexp.c','libunicode.c','cutils.c','dtoa.c') { "$qjs/$name" }
        Invoke-Compiler "$($paths.wasi)/bin/clang.exe" @flags "$sdkRoot/runtimes/quickjs/adapter.c" @sources -lsetjmp -lm -o $OutputPath
    } elseif ($Runtime -eq 'luau') {
        $luau = $paths.luau
        $flags += @(
            '-std=c++23', '-fno-exceptions', '-DLUA_USE_LONGJMP=1', '-D_WASI_EMULATED_PROCESS_CLOCKS',
            "-I$luau/VM/include", "-I$luau/Common/include", '-Wl,-z,stack-size=65536'
        )
        $sources = (Get-ChildItem -LiteralPath "$luau/Common/src","$luau/VM/src" -Filter '*.cpp' -File | Sort-Object FullName).FullName
        Invoke-Compiler "$($paths.wasi)/bin/clang++.exe" @flags "$sdkRoot/runtimes/luau/adapter.cpp" @sources -lsetjmp -lwasi-emulated-process-clocks -o $OutputPath
    } else { throw "Unknown interpreter $Runtime" }
}

function Build-ScriptPayload([string] $Id, [string] $OutputPath) {
    $src = "$packageRoot/shared/src"
    switch ($Id) {
        'javascript' { Copy-Item -LiteralPath "$src/addon.js" -Destination $OutputPath -Force }
        'typescript' {
            Invoke-Compiler "$($paths.ts)/lib/tsc.exe" --project "$src/tsconfig.json" --outDir (Split-Path -Parent $OutputPath)
        }
        'luau' {
            # Copy raw stdout. PowerShell versions before 7.4 transcode binary redirection.
            $start = [Diagnostics.ProcessStartInfo]::new("$($paths.luauc)/luau-compile.exe")
            $start.UseShellExecute = $false
            $start.CreateNoWindow = $true
            $start.RedirectStandardOutput = $true
            $start.RedirectStandardError = $true
            foreach ($arg in '--binary','-O2','-g0',"$src/addon.luau") { $start.ArgumentList.Add($arg) }
            "$($start.FileName) $($start.ArgumentList -join ' ')" | Add-Content -LiteralPath $compilerLog
            $stream = [IO.File]::Create($OutputPath)
            try {
                $proc = [Diagnostics.Process]::Start($start)
                try {
                    $stderr = $proc.StandardError.ReadToEndAsync()
                    $proc.StandardOutput.BaseStream.CopyTo($stream)
                    $proc.WaitForExit()
                    $diagnostics = $stderr.GetAwaiter().GetResult()
                    if ($diagnostics) { $diagnostics.TrimEnd() | Tee-Object -FilePath $compilerLog -Append | Out-Host }
                    if ($proc.ExitCode) {
                        $receipt.exitCode = $proc.ExitCode
                        throw "Luau compile failed with code $($proc.ExitCode)"
                    }
                } finally { $proc.Dispose() }
            } finally { $stream.Dispose() }
        }
        default { throw "Unknown script compiler $Id" }
    }
    $size = (Get-Item -LiteralPath $OutputPath).Length
    if (!$size -or $size -gt 16384) { throw "$Id payload must fit the 16 KiB guest buffer." }
}
