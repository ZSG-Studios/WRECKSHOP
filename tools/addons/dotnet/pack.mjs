// Operates only on the pinned, newly linked WASI reactor in a private build directory.
// No function renumbering. Append one passive segment, preserving every prior index.
import assert from 'node:assert/strict';
import { join } from 'node:path';
import { readFileSync as read, writeFileSync } from 'node:fs';

const input = read('linked.wasm');
assert(input.length < 16 * 1024 * 1024 && WebAssembly.validate(input));
const cat = parts => Buffer.concat(parts);
function u32(n) {
    const a = [];
    do { a.push((n & 127) | (n > 127 ? 128 : 0)); n >>>= 7; } while (n);
    return Buffer.from(a);
}
const frame = bytes => cat([u32(bytes.length), bytes]);
const vector = items => cat([u32(items.length), ...items]);
function reader(b) {
    let p = 0;
    function take(n) {
        assert(n <= b.length - p);
        p += n;
        return b.subarray(p - n, p);
    }
    function uint() {
        let value = 0;
        for (let shift = 0; shift <= 28; shift += 7) {
            const byte = b.readUInt8(p++);
            if (shift === 28) assert(byte < 16);
            value += (byte & 127) * 2 ** shift;
            if (byte < 128) return value;
        }
        assert.fail('LEB overflow');
    }
    function list(item) {
        const n = uint();
        assert(n <= 65536);
        const result = Array.from({length:n}, () => item());
        assert.equal(p, b.length);
        return result;
    }
    return { uint, list, done: () => p === b.length, blob: () => take(uint()) };
}

const r = reader(input.subarray(8));
const parts = [];
while (!r.done()) {
    assert(parts.length < 128);
    parts.push({ id:r.uint(), body:r.blob() });
}
function section(id) {
    const found = parts.filter(x => x.id === id);
    assert.equal(found.length, 1);
    return found[0];
}
const imports = reader(section(2).body).uint();
assert.equal(imports, 22);
const exports = section(7);
const ex = reader(exports.body);
let marker;
const entries = ex.list(() => {
    const name = ex.blob(), kind = ex.uint(), index = ex.uint();
    if (name.toString() === 'copy_passive') {
        assert(kind === 0 && marker === undefined && index >= imports);
        marker = index - imports;
        return null;
    }
    return cat([frame(name), u32(kind), u32(index)]);
});
assert(marker !== undefined);
exports.body = vector(entries.filter(Boolean));

const data = section(11);
const segment = reader(data.body).uint();
assert(segment > 0 && segment < 65536);
const code = section(10);
const cr = reader(code.body);
const bodies = cr.list(() => cr.blob());
assert.deepEqual(bodies[marker], Buffer.of(0, 0, 11)); // locals=0, unreachable, end
// locals=0, local.get dst/src/len, memory.init <segment> <memory 0>, end.
bodies[marker] = cat([Buffer.of(0,32,0,32,1,32,2,252,8), u32(segment), Buffer.of(0,11)]);
code.body = vector(bodies.map(frame));

const rows = JSON.parse(read('catalog.json','utf8'));
assert.equal(rows.length,181);
const payload = cat(rows.slice(0,180).map(row => {
    assert(/^[A-Za-z0-9_.-]+\.dll$/.test(row.name));
    return read(join(process.argv[3], row.name));
}));
assert.equal(payload.length,17777928);
const prefix = u32(segment);
assert(data.body.subarray(0,prefix.length).equals(prefix));
data.body = cat([u32(segment+1), data.body.subarray(prefix.length), Buffer.of(1), frame(payload)]);
if (parts.some(x => x.id === 12)) {
    const count = section(12);
    assert.deepEqual(count.body, prefix);
    count.body = u32(segment+1);
} else {
    parts.splice(parts.indexOf(code), 0, { id:12, body:u32(segment+1) });
}
const result = cat([input.subarray(0,8), ...parts.map(x => cat([u32(x.id),frame(x.body)]))]);
assert(result.length <= 40*1024*1024 && WebAssembly.validate(result));
writeFileSync(process.argv[2], result, {flag:'wx'});
