namespace Wreck.Managed;

// Gameplay receives only the already-masked values approved by the host.
public readonly record struct TickRequest(int Dx, int Xmm, bool Contact, uint Steps, uint Hits);

public readonly record struct TickReply(int Dx, int Xmm, bool ContactAck, uint Steps, uint Hits);
