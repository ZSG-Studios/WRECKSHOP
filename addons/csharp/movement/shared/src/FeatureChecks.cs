using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net.Sockets;
using System.Numerics;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

namespace Wreck.Managed;

/// <summary>Runs on demand through the managed diagnostic export.</summary>
public static class FeatureChecks
{
    private const int Collections = 1 << 0;
    private const int Linq = 1 << 1;
    private const int Events = 1 << 2;
    private const int Exceptions = 1 << 3;
    private const int Reflection = 1 << 4;
    private const int AsyncAwait = 1 << 5;
    private const int Json = 1 << 6;
    private const int Utf8Streams = 1 << 7;
    private const int RegexMatching = 1 << 8;
    private const int Numerics = 1 << 9;
    private const int DateTime = 1 << 10;
    private const int GcSurvivors = 1 << 11;
    private const int Compression = 1 << 12; // Required by the Windows movement fixture.
    private const int EmptyEnvironment = 1 << 13;
    private const int UnreachableFile = 1 << 14;
    private const int SocketDenied = 1 << 15;

    public static int Run()
    {
        return PassBit(Collections, CheckCollections)
            | PassBit(Linq, CheckLinq)
            | PassBit(Events, CheckEvents)
            | PassBit(Exceptions, CheckExceptions)
            | PassBit(Reflection, CheckReflection)
            | PassBit(AsyncAwait, CheckAsyncAwait)
            | PassBit(Json, CheckJson)
            | PassBit(Utf8Streams, CheckUtf8Streams)
            | PassBit(RegexMatching, CheckRegex)
            | PassBit(Numerics, CheckNumerics)
            | PassBit(DateTime, CheckDateTime)
            | PassBit(GcSurvivors, CheckGcSurvivors)
            | PassBit(Compression, CheckCompression)
            | PassBit(EmptyEnvironment, CheckEmptyEnvironment)
            | PassBit(UnreachableFile, CheckUnreachableFile)
            | PassBit(SocketDenied, CheckSocketDenied);
    }

    private static int PassBit(int bit, Func<bool> check)
    {
        // An unavailable library feature leaves its own bit clear.
        try
        {
            return check() ? bit : 0;
        }
        catch (Exception error) when (error is not OutOfMemoryException)
        {
            return 0;
        }
    }

    public sealed class Sample
    {
        public string Name { get; set; } = string.Empty;
        public int Count { get; set; }
    }

    private sealed class Counter
    {
        public event Action<int>? Changed;
        public void Publish(int count) => Changed?.Invoke(count);
    }

    private static bool CheckCollections()
    {
        var samples = new List<Sample> { new() { Name = "cargo", Count = 2 } };
        var byName = new Dictionary<string, Sample>(StringComparer.Ordinal)
        {
            [samples[0].Name] = samples[0],
        };
        samples[0].Count += 3;
        return byName.TryGetValue("cargo", out var cargo) && cargo.Count == 5
            && !byName.ContainsKey("Cargo");
    }

    private static bool CheckLinq()
    {
        int[] input = { 1, 2, 3, 4 };
        return input.Where(value => value % 2 == 0).Select(value => value * value).Sum() == 20;
    }

    private static bool CheckEvents()
    {
        var counter = new Counter();
        int total = 0;
        Action<int> handler = count => total += count;
        counter.Changed += handler;
        counter.Publish(3);
        counter.Publish(4);
        counter.Changed -= handler;
        counter.Publish(100);
        return total == 7;
    }

    private static bool CheckExceptions()
    {
        bool caught = false;
        bool cleanedUp = false;
        try
        {
            _ = int.Parse("invalid", System.Globalization.CultureInfo.InvariantCulture);
        }
        catch (FormatException)
        {
            caught = true;
        }
        finally
        {
            cleanedUp = true;
        }

        return caught && cleanedUp;
    }

    private static bool CheckReflection()
    {
        var property = typeof(Sample).GetProperty(nameof(Sample.Count));
        if (property?.PropertyType != typeof(int))
            return false;

        var sample = new Sample();
        property.SetValue(sample, 41);
        return sample.Count == 41 && property.GetValue(sample) is 41;
    }

    private static async Task<int> AwaitValue(Task<int> pending)
    {
        return 1 + await pending.ConfigureAwait(false);
    }

    private static bool CheckAsyncAwait()
    {
        var completion = new TaskCompletionSource<int>();
        Task<int> resumed = AwaitValue(completion.Task);
        bool suspended = !resumed.IsCompleted;
        completion.SetResult(41);
        // The single-threaded fixture never blocks or starts a worker.
        return suspended && resumed.IsCompletedSuccessfully && resumed.GetAwaiter().GetResult() == 42;
    }

    private static bool CheckJson()
    {
        var sample = new Sample { Name = "cargo", Count = 7 };
        string encoded = JsonSerializer.Serialize(sample);
        using var document = JsonDocument.Parse(encoded);
        var decoded = JsonSerializer.Deserialize<Sample>(encoded);
        return document.RootElement.GetProperty(nameof(Sample.Count)).GetInt32() == 7
            && decoded is { Name: "cargo", Count: 7 };
    }

    private static bool CheckUtf8Streams()
    {
        const string text = "cargo \u03BB \U0001F4E6";
        var encoding = new UTF8Encoding(encoderShouldEmitUTF8Identifier: false, throwOnInvalidBytes: true);
        using var stream = new MemoryStream();
        using (var writer = new StreamWriter(stream, encoding, bufferSize: 128, leaveOpen: true))
            writer.Write(text);

        if (stream.Length != 13)
            return false;

        stream.Position = 0;
        using var reader = new StreamReader(stream, encoding, detectEncodingFromByteOrderMarks: false);
        return reader.ReadToEnd() == text;
    }

    private static bool CheckRegex()
    {
        var regex = new Regex(@"\A([a-z]+)-([0-9]{2})\z", RegexOptions.CultureInvariant,
            TimeSpan.FromMilliseconds(100));
        Match match = regex.Match("cargo-42");
        return match.Success && match.Groups[1].Value == "cargo" && match.Groups[2].Value == "42"
            && !regex.IsMatch("cargo-420");
    }

    private static bool CheckNumerics()
    {
        var sample = new Vector3(2, 3, 6);
        var wide = (BigInteger.One << 80) + 42;
        return Vector3.Dot(sample, sample) == 49 && (int)(wide % 256) == 42;
    }

    private static bool CheckDateTime()
    {
        var start = new DateTimeOffset(2024, 2, 28, 23, 30, 0, TimeSpan.Zero);
        var end = start.AddMinutes(90);
        return end.Day == 29 && end.Hour == 1 && end.Minute == 0
            && end - start == TimeSpan.FromMinutes(90);
    }

    private static bool CheckGcSurvivors()
    {
        var survivors = new List<byte[]> { new byte[128], new byte[256] };
        survivors[1][37] = 73;
        int generation = GC.MaxGeneration;
        int collections = GC.CollectionCount(generation);
        GC.Collect(generation, GCCollectionMode.Forced, blocking: true);
        return GC.CollectionCount(generation) > collections && survivors[0].Length == 128
            && survivors[1].Length == 256 && survivors[1][37] == 73;
    }

    private static bool CheckCompression()
    {
        byte[] payload = Encoding.UTF8.GetBytes(new string('x', 256) + "cargo");
        using var compressed = new MemoryStream();
        using (var writer = new GZipStream(compressed, CompressionLevel.Fastest, leaveOpen: true))
            writer.Write(payload);
        if (compressed.Length <= 0 || compressed.Length >= payload.Length)
            return false;

        compressed.Position = 0;
        using var reader = new GZipStream(compressed, CompressionMode.Decompress);
        var decoded = new byte[payload.Length];
        reader.ReadExactly(decoded);
        return decoded.AsSpan().SequenceEqual(payload) && reader.ReadByte() == -1;
    }

    private static bool CheckEmptyEnvironment() => Environment.GetEnvironmentVariables().Count == 0;

    private static bool CheckUnreachableFile()
    {
        try
        {
            // A synthetic guest path. No content is read, even if the open is allowed.
            using var file = File.OpenRead("/wreck-managed-capability-probe/absent");
            return false;
        }
        catch (Exception error) when (error is UnauthorizedAccessException or NotSupportedException
            or FileNotFoundException or DirectoryNotFoundException)
        {
            // WASI may report an absent path when there is no preopened directory.
            return true;
        }
    }

    private static bool CheckSocketDenied()
    {
        try
        {
            // Probe creation only. No address, bind, connection, send or DNS lookup.
            using var socket = new Socket(AddressFamily.InterNetwork, SocketType.Stream, ProtocolType.Tcp);
            return false;
        }
        catch (NotSupportedException)
        {
            return true;
        }
        catch (SocketException error) when (error.SocketErrorCode is SocketError.AccessDenied
            or SocketError.OperationNotSupported or SocketError.ProtocolNotSupported
            or SocketError.SocketNotSupported or SocketError.AddressFamilyNotSupported)
        {
            return true;
        }
    }
}
