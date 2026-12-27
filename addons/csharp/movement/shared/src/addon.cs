using System.Collections.Generic;
using Wreck.Gameplay;
using Wreck.Managed;

namespace Wreck.Addons;

internal sealed class GameplayAddon
{
    private readonly List<MovementRule> movement = [new EchoMovementRule()];
    private readonly int[] recentPositions = [12, 24, 36, 48, 60, 72, 84, 96];
    private int nextPosition;

    internal TickReply OnTick(TickRequest request) => new(
        movement[0].Move(request.Dx), request.Xmm, request.Contact,
        request.Steps + 1, request.Hits + (request.Contact ? 1u : 0u));

    // Only accepted ticks update this private history. Reply counters come from
    // the authorized request so a freshly loaded store can resume a checkpoint.
    internal void RecordTick(TickReply reply)
    {
        recentPositions[nextPosition] = reply.Xmm;
        nextPosition = (nextPosition + 1) % recentPositions.Length;
    }

    internal bool CheckSurvivors() =>
        movement.Count == 1 && movement[0].Name == "===" &&
        movement[0].Move(-1) == -1 && movement[0].Move(1) == 1 &&
        recentPositions is [12, 24, 36, 48, 60, 72, 84, 96] && nextPosition == 0;
}
