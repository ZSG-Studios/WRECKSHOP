using System;
using System.Runtime.InteropServices;

namespace Wreck.Managed;

// Linked into Wreck.Addon.dll so Mono can find the entry methods in that assembly.
public static unsafe class Bridge
{
    private const int WireBytes = 48;
    private const uint AbiVersion = 2;
    private const uint Move = 1, ReadX = 2, Contact = 4, All = Move | ReadX | Contact;

    [StructLayout(LayoutKind.Sequential)]
    private struct WreckRequest
    {
        public uint Bytes, Version, Owner, Generation, Sequence, Caps;
        public int Xmm, Dx;
        public uint Contact, Steps, Hits, Reserved;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct WreckReply
    {
        public uint Bytes, Version, Owner, Generation, Sequence, Actions;
        public int Dx, Xmm;
        public uint Steps, Hits, ContactAck, Reserved;
    }

    private static byte* wire;
    private static global::Wreck.Addons.GameplayAddon? addon;
    private static uint ticks;

    public static int Bind(int wireAddress)
    {
        // The native guest supplies a reserved, aligned buffer in its own linear memory.
        if (wire != null || wireAddress <= 0 || (wireAddress & 3) != 0 ||
            sizeof(WreckRequest) != WireBytes || sizeof(WreckReply) != WireBytes)
            return 0;

        // Check the executing Mono runtime before constructing or proving the addon.
        if (Environment.Version.Major < 11)
            return 0;

        var candidate = new global::Wreck.Addons.GameplayAddon();
        int generation = GC.MaxGeneration;
        int before = GC.CollectionCount(generation);
        GC.Collect(generation, GCCollectionMode.Forced, blocking: true);
        if (GC.CollectionCount(generation) <= before || !candidate.CheckSurvivors())
            return 0;

        addon = candidate;
        wire = (byte*)(nuint)(uint)wireAddress;
        return wireAddress;
    }

    public static void Exchange(int bytes)
    {
        if (wire == null || addon is not { } active)
            return;

        uint* resultBytes = (uint*)(wire + WireBytes);
        *resultBytes = 0;
        if (bytes != WireBytes)
            return;

        // Wasm is little-endian and the native wire address is four-byte aligned.
        WreckRequest request = *(WreckRequest*)wire;
        if (!IsValid(in request))
            return;

        bool contact = request.Contact != 0;
        uint nextSteps = request.Steps + 1;
        uint nextHits = request.Hits + request.Contact;
        TickReply tick = active.OnTick(new TickRequest(
            request.Dx, request.Xmm, contact, request.Steps, request.Hits));
        if (tick.Dx != request.Dx || tick.Xmm != request.Xmm || tick.ContactAck != contact ||
            tick.Steps != nextSteps || tick.Hits != nextHits)
            return;

        *(WreckReply*)wire = new WreckReply
        {
            Bytes = WireBytes,
            Version = AbiVersion,
            Owner = request.Owner,
            Generation = request.Generation,
            Sequence = request.Sequence,
            Actions = request.Caps,
            Dx = tick.Dx,
            Xmm = tick.Xmm,
            Steps = tick.Steps,
            Hits = tick.Hits,
            ContactAck = request.Contact,
            Reserved = 0,
        };
        active.RecordTick(tick);
        ticks = unchecked(ticks + 1);
        *resultBytes = WireBytes;
    }

    public static int Proof() => addon is null ? 0 : 1;
    public static int Features() => FeatureChecks.Run();
    public static int Ticks() => unchecked((int)ticks);

    private static bool IsValid(in WreckRequest request) =>
        request.Bytes == WireBytes && request.Version == AbiVersion &&
        request.Owner != 0 && request.Generation != 0 && request.Sequence != 0 &&
        (request.Caps & ~All) == 0 && request.Dx is >= -1 and <= 1 &&
        request.Xmm is >= -9000 and <= 9000 && request.Contact <= 1 && request.Reserved == 0 &&
        request.Hits <= request.Steps && request.Steps < uint.MaxValue &&
        ((request.Caps & Move) != 0 || request.Dx == 0) &&
        ((request.Caps & ReadX) != 0 || request.Xmm == 0) &&
        ((request.Caps & Contact) != 0 || request.Contact == 0);
}
