param([string]$InputHeader,[string]$OutputHeader)
$ErrorActionPreference = 'Stop'
# Framework-only static Wasm helpers, plus private noncryptographic hash seeding.
# The full generated registration table also contains WASI HTTP and other
# services. Never compile that table or any managed callback exports from it.
$allowed = [ordered]@{
    'libSystem.IO.Compression.Native' = @(
        'Crc32','Deflate','DeflateEnd','DeflateInit2_','DeflateReset',
        'Inflate','InflateEnd','InflateInit2_','InflateReset2_'
    ) | ForEach-Object { "CompressionNative_$_" }
    'libSystem.Native' = @(
        'Close','ConvertErrorPalToPlatform','ConvertErrorPlatformToPal','FreeEnviron',
        'GetEnv','GetEnviron','GetErrNo','GetLowResolutionTimestamp','GetMaximumAddressSize',
        'GetSocketAddressSizes','PlatformSupportsDualModeIPv4PacketInfo','Stat',
        'LChflagsCanSetHiddenFlag','CanGetHiddenFlag',
        'GetNonCryptographicallySecureRandomBytes','GetSystemTimeAsTicks','GetTimestamp',
        'Open','SetErrNo','Socket','StrErrorR'
    ) | ForEach-Object { "SystemNative_$_" }
}
$generated = Get-Content -LiteralPath $InputHeader
# Invariant mode has no ICU. Reject lookups through a normal empty table
# instead of falling through to the driver's special ICU handle.
$tables = @('    {"System.Globalization.Native", NULL, 0},')
$lines = @('#include <stdlib.h>', '#include "noncrypto.h"')
foreach ($module in $allowed.Keys) {
    $table = $module.Replace('.','_') + '_imports'
    [string[]]$names = $allowed[$module]
    [array]::Sort($names, [StringComparer]::Ordinal)
    foreach ($name in $names) {
        $prototype = @($generated -cmatch "^(?:void|u?int(?:32|64)_t)(?: \*)? $name \(.*\);$")
        $entry = @($generated -cmatch ('^\s*\{"' + $name + '", ' + $name + '\},'))
        if ($prototype.Count -ne 1 -or $entry.Count -ne 1) { throw "Unexpected SDK binding $name" }
        $lines += $prototype
    }
    $lines += "static PinvokeImport $table[] = {"
    foreach ($name in $names) {
        $target = if ($name -ceq "SystemNative_GetNonCryptographicallySecureRandomBytes") { "guest_noncrypto_bytes" } else { $name }
        $lines += '    {"' + $name + '", ' + $target + '},'
    }
    $lines += '};'
    $tables += '    {"' + $module + '", ' + $table + ', ' + $names.Length + '},'
}
$lines += 'static PinvokeTable pinvoke_tables[] = {'
$lines += $tables
$lines += '};'
$lines | Set-Content -LiteralPath $OutputHeader -Encoding ascii
