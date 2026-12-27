namespace Wreck.Gameplay;

public abstract class MovementRule
{
    protected MovementRule(string name) => Name = name;

    public string Name { get; }
    public abstract int Move(int requested);
}

public sealed class EchoMovementRule : MovementRule
{
    public EchoMovementRule() : base(new string('=', 3)) { }

    public override int Move(int requested) => requested;
}
