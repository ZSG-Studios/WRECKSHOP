// Validate the newly linked reactor without instantiating it or loading any addon.
import assert from 'node:assert/strict';
import { readFileSync, statSync } from 'node:fs';

const path = process.argv[2];
assert(statSync(path).size <= 40 * 1024 * 1024, 'dotnet.wasm exceeds 40 MiB');
const bytes = readFileSync(path);
assert(WebAssembly.validate(bytes), 'Expected a valid core Wasm module');

// WASI Preview 1 import allowlist. The host denies file/descriptor calls,
// poll and exit, provides an empty environment and supplies synthetic clocks.
const wasi = new Map(Object.entries({
    environ_get: 'ii/i', environ_sizes_get: 'ii/i',
    clock_res_get: 'ii/i', clock_time_get: 'iIi/i',
    fd_close: 'i/i', fd_fdstat_get: 'ii/i', fd_fdstat_set_flags: 'ii/i',
    fd_filestat_get: 'ii/i', fd_filestat_set_size: 'iI/i', fd_pread: 'iiiIi/i',
    fd_prestat_get: 'ii/i', fd_prestat_dir_name: 'iii/i', fd_read: 'iiii/i',
    fd_seek: 'iIii/i', fd_tell: 'ii/i', fd_write: 'iiii/i',
    path_filestat_get: 'iiiii/i', path_open: 'iiiiiIIii/i',
    path_readlink: 'iiiiii/i', path_unlink_file: 'iii/i',
    poll_oneoff: 'iiii/i', proc_exit: 'i/'
}));
const expected = new Map(Object.entries({
    _initialize: '/', wreck_managed_alloc: 'i/i', wreck_managed_load: 'i/i',
    wreck_buffer: '/i', wreck_exchange: 'i/i', wreck_managed_proof: '/i',
    wreck_managed_features: '/i', wreck_managed_ticks: '/i'
}));

let pos = 8;
function uint() {
    let x = 0, shift = 0, b;
    do {
        assert(pos < bytes.length && shift <= 28);
        b = bytes[pos++];
        x += (b & 127) * 2 ** shift;
        shift += 7;
    } while (b & 128);
    return x;
}
function name() {
    const size = uint();
    const start = pos;
    pos += size;
    return bytes.toString('utf8', start, pos);
}
function vector(item) {
    const n = uint();
    assert(n <= 65536);
    return Array.from({ length: n }, item);
}
const valueTypes = () => vector(() => {
    const b = bytes[pos++];
    return b === 0x7f ? 'i' : b === 0x7e ? 'I' : '?';
}).join('');

const types = [], functions = [], imports = [];
let pages = 0, table = false, memory = false;
while (pos < bytes.length) {
    const id = bytes[pos++];
    const length = uint();
    const end = pos + length;
    switch (id) {
        case 1:
            vector(() => {
                assert.equal(bytes[pos++], 0x60);
                types.push(valueTypes() + '/' + valueTypes());
            });
            break;
        case 2:
            vector(() => {
                assert.equal(name(), 'wasi_snapshot_preview1');
                const entry = name();
                assert.equal(bytes[pos++], 0, 'function imports only');
                const type = uint();
                assert(wasi.has(entry), 'Unexpected or duplicate WASI import ' + entry);
                assert.equal(types[type], wasi.get(entry), entry);
                wasi.delete(entry);
                imports.push(entry);
                functions.push(type);
            });
            break;
        case 3:
            vector(() => functions.push(uint()));
            break;
        case 4:
            assert.equal(uint(), 1, 'one table');
            assert.equal(bytes[pos++], 0x70, 'funcref');
            assert.equal(uint(), 1, 'bounded table');
            uint();
            assert(uint() <= 65536, 'table limit');
            table = true;
            break;
        case 5:
            assert.equal(uint(), 1, 'one memory');
            assert.equal(uint(), 1, 'private bounded wasm32 memory');
            pages = uint();
            assert.equal(uint(), 1024, '64 MiB maximum');
            break;
        case 7:
            vector(() => {
                const entry = name(), kind = bytes[pos++], index = uint();
                if (entry === 'memory') {
                    assert.equal(kind, 2);
                    assert.equal(index, 0);
                    memory = true;
                } else {
                    assert.equal(kind, 0);
                    assert(index >= imports.length && expected.has(entry), 'Unexpected export ' + entry);
                    assert.equal(types[functions[index]], expected.get(entry), entry);
                    expected.delete(entry);
                }
            });
            break;
        case 8: throw Error('Unexpected implicit startup');
        default: pos = end;
    }
    assert.equal(pos, end);
}
assert(table && pages > 0 && memory && !expected.size, 'Incomplete Mono ABI');
console.log('Mono WASI', { bytes: bytes.length, initialPages: pages, imports, unusedAllowedImports: [...wasi.keys()] });
