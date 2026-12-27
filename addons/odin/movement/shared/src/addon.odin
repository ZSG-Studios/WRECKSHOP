package movement

wire: [16]u32

@(export)
wreck_buffer :: proc "c" () -> u32 {
	return u32(uintptr(&wire))
}

@(export)
wreck_exchange :: proc "c" (bytes: u32) -> u32 {
	if bytes != 48 || wire[0] != 48 || wire[1] != 2 ||
	   wire[2] == 0 || wire[3] == 0 || wire[4] == 0 || wire[11] != 0 {
		return 0
	}
	caps := wire[5]
	x, dx := i32(wire[6]), i32(wire[7])
	contact, steps, hits := wire[8], wire[9], wire[10]
	if caps > 7 || x < -9000 || x > 9000 || dx < -1 || dx > 1 ||
	   contact > 1 || hits > steps || steps == 0xffff_ffff ||
	   ((caps & 1) == 0 && dx != 0) || ((caps & 2) == 0 && x != 0) ||
	   ((caps & 4) == 0 && contact != 0) {
		return 0
	}

	wire[6], wire[7] = u32(dx), u32(x)
	wire[8], wire[9], wire[10] = steps + 1, hits + contact, contact
	return 48
}
