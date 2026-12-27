module movement;

// The first six words identify the request and its grants. Preserve them in the reply.
uint[16] wire;

fn uint wreck_buffer() @export("wreck_buffer")
{
    return (uint)(uptr)&wire;
}

fn uint wreck_exchange(uint bytes) @export("wreck_exchange")
{
    if (bytes != 48 || wire[0] != 48 || wire[1] != 2 ||
        !wire[2] || !wire[3] || !wire[4] || wire[11]) return 0;

    uint caps = wire[5];
    int x = (int)wire[6];
    int dx = (int)wire[7];
    uint contact = wire[8];
    uint steps = wire[9];
    uint hits = wire[10];
    if (caps > 7 || x < -9000 || x > 9000 || dx < -1 || dx > 1 ||
        contact > 1 || hits > steps || steps == 0xffff_ffff ||
        (!(caps & 1) && dx) || (!(caps & 2) && x) || (!(caps & 4) && contact)) return 0;

    wire[6] = (uint)dx;
    wire[7] = (uint)x;
    wire[8] = steps + 1;
    wire[9] = hits + contact;
    wire[10] = contact;
    return 48;
}
