// A static region in Wasm memory keeps the exchange independent of the GC.
const wire: usize = memory.data(64, 4);

export function wreck_buffer(): u32 {
  return <u32>wire;
}

export function wreck_exchange(bytes: u32): u32 {
  if (bytes != 48 || load<u32>(wire) != 48 || load<u32>(wire, 4) != 2 ||
      !load<u32>(wire, 8) || !load<u32>(wire, 12) || !load<u32>(wire, 16) ||
      load<u32>(wire, 44) != 0) return 0;

  const caps = load<u32>(wire, 20);
  const x = load<i32>(wire, 24);
  const dx = load<i32>(wire, 28);
  const contact = load<u32>(wire, 32);
  const steps = load<u32>(wire, 36);
  const hits = load<u32>(wire, 40);
  if (caps > 7 || x < -9000 || x > 9000 || dx < -1 || dx > 1 ||
      contact > 1 || hits > steps || steps == 0xffffffff ||
      (!(caps & 1) && dx != 0) || (!(caps & 2) && x != 0) ||
      (!(caps & 4) && contact != 0)) return 0;

  store<i32>(wire, dx, 24);
  store<i32>(wire, x, 28);
  store<u32>(wire, steps + 1, 32);
  store<u32>(wire, hits + contact, 36);
  store<u32>(wire, contact, 40);
  return 48;
}
