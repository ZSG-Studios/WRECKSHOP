// Build host only. Inspect pinned framework metadata without loading guest assemblies.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;

if (args.Length != 3 || !args.All(Path.IsPathFullyQualified))
    throw new ArgumentException("Expected absolute runtime, generated bindings and work directories.");
CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
WriteFramework(args[0], args[1], args[2]);
WriteBindings(args[1], args[2]);

static void WriteFramework(string runtime, string generated, string work)
{
    const string core = "System.Private.CoreLib.dll";
    var files = Directory.GetFiles(Path.Combine(runtime, "lib", "net11.0"), "*.dll");
    Array.Sort(files, StringComparer.Ordinal);
    if (files.Length != 180)
        throw new InvalidDataException("Expected 180 passive .NET 11.0.1 assemblies.");

    var names = new List<string>();
    var header = new List<string> { "static const Framework framework[] = {" };
    long offset = 0;
    foreach (string file in files.Append(Path.Combine(runtime, "native", core)))
    {
        var info = new FileInfo(file);
        var id = AssemblyName.GetAssemblyName(info.FullName);
        var token = id.GetPublicKeyToken();
        var version = id.Version;
        if (token is not { Length: 8 } || !string.IsNullOrEmpty(id.CultureName) ||
            id.Name + ".dll" != info.Name || info.Name.Length > 127 ||
            !Regex.IsMatch(info.Name, @"\A[A-Za-z0-9_.-]+\.dll\z") ||
            version is null || version.Build < 0 || version.Revision < 0)
            throw new InvalidDataException($"Unexpected framework identity in {info.Name}.");

        bool linked = names.Count == 180;
        if (linked != (info.Name == core) || (linked && info.Length != 5_372_712))
            throw new InvalidDataException("Unexpected CoreLib location or size.");
        long start = linked ? 0 : offset;
        string parts = version.ToString(4).Replace('.', ',');
        string key = Convert.ToHexString(token).ToLowerInvariant();
        header.Add($"    {{{start}, {info.Length}, {{{parts}}}, \"{key}\", \"{info.Name}\"}},");
        names.Add(info.Name);
        if (!linked) offset += info.Length;
    }
    if (offset != 17_777_928) throw new InvalidDataException("Framework image sizes changed.");
    header.Add("};");
    var options = File.ReadAllBytes(Path.Combine(generated, "runtimeconfig.bin"));
    if (options.Length == 0) throw new InvalidDataException("Empty Mono runtime configuration.");
    header.Add("static const unsigned char runtime_options[] = { " + string.Join<byte>(",", options) + " };");
    File.WriteAllLines(Path.Combine(work, "framework.txt"), names, Encoding.ASCII);
    File.WriteAllLines(Path.Combine(work, "framework.h"), header, Encoding.ASCII);
}

static void WriteBindings(string generated, string work)
{
    // Only take exact framework prototypes from the generator. Its complete table
    // and managed callback exports must never be compiled into the reactor.
    string[] sdk = File.ReadAllLines(Path.Combine(generated, "pinvoke-table.h"));
    var lines = new List<string> { "#include <stdlib.h>", "#include \"noncrypto.h\"" };
    var tables = new List<string> { "    {\"System.Globalization.Native\", NULL, 0}," };
    AddModule("libSystem.IO.Compression.Native", "CompressionNative_", [
        "Crc32", "Deflate", "DeflateEnd", "DeflateInit2_", "DeflateReset",
        "Inflate", "InflateEnd", "InflateInit2_", "InflateReset2_"
    ]);
    AddModule("libSystem.Native", "SystemNative_", [
        "Close", "ConvertErrorPalToPlatform", "ConvertErrorPlatformToPal", "FreeEnviron",
        "GetEnv", "GetEnviron", "GetErrNo", "GetLowResolutionTimestamp", "GetMaximumAddressSize",
        "GetSocketAddressSizes", "PlatformSupportsDualModeIPv4PacketInfo", "Stat",
        "LChflagsCanSetHiddenFlag", "CanGetHiddenFlag", "GetNonCryptographicallySecureRandomBytes",
        "GetSystemTimeAsTicks", "GetTimestamp", "Open", "SetErrNo", "Socket", "StrErrorR"
    ]);
    lines.Add("static PinvokeTable pinvoke_tables[] = {");
    lines.AddRange(tables);
    lines.Add("};");
    File.WriteAllLines(Path.Combine(work, "pinvoke-tables-default.h"), lines, Encoding.ASCII);

    void AddModule(string module, string prefix, string[] suffixes)
    {
        string table = module.Replace('.', '_') + "_imports";
        string[] names = suffixes.Select(s => prefix + s).Order(StringComparer.Ordinal).ToArray();
        foreach (string name in names)
        {
            string pattern = @"^(?:void|u?int(?:32|64)_t)(?: \*)? " + name + @" \(.*\);$";
            var prototypes = sdk.Where(line => Regex.IsMatch(line, pattern)).ToArray();
            string entry = "{\"" + name + "\", " + name + "},";
            if (prototypes.Length != 1 ||
                sdk.Count(line => line.TrimStart().StartsWith(entry, StringComparison.Ordinal)) != 1)
                throw new InvalidDataException($"Unexpected SDK binding {name}.");
            lines.Add(prototypes[0]);
        }
        lines.Add("static PinvokeImport " + table + "[] = {");
        foreach (string name in names)
        {
            string target = name == "SystemNative_GetNonCryptographicallySecureRandomBytes"
                ? "guest_noncrypto_bytes" : name;
            lines.Add($"    {{\"{name}\", {target}}},");
        }
        lines.Add("};");
        tables.Add($"    {{\"{module}\", {table}, {names.Length}}},");
    }
}
