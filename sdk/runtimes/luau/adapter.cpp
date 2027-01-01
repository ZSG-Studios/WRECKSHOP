#include "../../abi/abi.h"
#include <lua.h>
#include <lualib.h>
#include <stdlib.h>
#include <string.h>

namespace {
// One reactor per private store. Dropping the store releases the whole VM.
alignas(WreckRequest) char scratch[16384];
constexpr size_t limit = 2 * 1024 * 1024;
lua_State* vm = nullptr;
size_t liveBytes = 0;
bool denied = false;
int functionRef = 0;
int bufferRef = 0;

void* allocate(void*, void* ptr, size_t oldSize, size_t newSize) {
    const size_t retained = liveBytes - (ptr ? oldSize : 0);
    if (newSize > limit - retained) {
        denied = true;
        return nullptr;
    }
    if (!newSize) {
        free(ptr);
        liveBytes = retained;
        return nullptr;
    }
    void* result = realloc(ptr, newSize);
    if (result) liveBytes = retained + newSize;
    return result;
}

void library(lua_State* L, lua_CFunction open, const char* name) {
    lua_pushcfunction(L, open, nullptr);
    lua_pushstring(L, name);
    lua_call(L, 1, 0);
}

int initialize(lua_State* L) {
    const auto bytes = *static_cast<const uint32_t*>(lua_touserdata(L, 1));
    library(L, luaopen_base, "");
    library(L, luaopen_buffer, LUA_BUFFERLIBNAME);
    constexpr const char* blocked[] = {
        "os", "debug", "io", "package", "require", "loadfile", "dofile",
        "getfenv", "setfenv", "collectgarbage", "print"
    };
    for (const char* name : blocked) {
        lua_pushnil(L);
        lua_setglobal(L, name);
    }
    luaL_sandbox(L);

    // Only the host's pinned compiler supplies trusted fixture bytecode.
    if (luau_load(L, "addon", scratch, bytes, 0) != 0)
        lua_error(L);
    lua_call(L, 0, 1);
    if (!lua_isfunction(L, -1)) luaL_error(L, "missing exchange function");
    functionRef = lua_ref(L, -1);
    lua_newbuffer(L, sizeof(WreckRequest));
    bufferRef = lua_ref(L, -1);
    return 0;
}

uint32_t load(uint32_t bytes) {
    if (vm || !bytes || bytes > sizeof scratch) return 0;
    denied = false;
    lua_State* L = lua_newstate(allocate, nullptr);
    if (!L) return 0;
    const int status = lua_cpcall(L, initialize, &bytes);
    memset(scratch, 0, sizeof scratch);
    if (status != LUA_OK || denied) {
        lua_close(L);
        return 0;
    }
    vm = L;
    return 1;
}
} // namespace

// WASI SDK 35 stdio links a futex wait even in this single-threaded reactor.
// A contended lock cannot make progress here. Trap rather than wait or fake success.
extern "C" [[noreturn]] void __wrap___futexwait(volatile void*, int, int) {
    __builtin_trap();
}

extern "C" uint32_t wreck_buffer() {
    return static_cast<uint32_t>(reinterpret_cast<uintptr_t>(scratch));
}

extern "C" uint32_t wreck_load(uint32_t bytes) { return load(bytes); }

extern "C" uint32_t wreck_exchange(uint32_t bytes) {
    if (!vm || bytes != sizeof(WreckRequest)) return 0;
    denied = false;
    lua_getref(vm, functionRef);
    lua_getref(vm, bufferRef);
    size_t size = 0;
    void* input = lua_tobuffer(vm, -1, &size);
    if (!input || size != sizeof(WreckRequest)) {
        lua_pop(vm, 2);
        return 0;
    }
    memcpy(input, scratch, size);
    // The worker checks the returned record independently of the script.
    uint32_t written = 0;
    if (lua_pcall(vm, 1, 1, 0) == LUA_OK && !denied) {
        const void* output = lua_tobuffer(vm, -1, &size);
        if (output && size == sizeof(WreckReply)) {
            memcpy(scratch, output, size);
            written = sizeof(WreckReply);
        }
    }
    lua_pop(vm, 1); // reply or protected-call error
    return written;
}
