#include "../../abi/abi.h"
#include "quickjs.h"
#include <stdlib.h>
#include <string.h>

enum { SOURCE_MAX = 16384, HEAP_MAX = 2 * 1024 * 1024 };
static _Alignas(8) uint8_t scratch[SOURCE_MAX + 1];
static JSContext *ctx;
static JSValue tick;

// Track requested storage even when QuickJS lacks malloc_usable_size.
typedef union { size_t size; max_align_t alignment; } Header;

static size_t capacity(const void *p) {
    return p ? ((const Header *)p)[-1].size : 0;
}

static void release(JSMallocState *s, void *p) {
    if (!p) return;
    s->malloc_size -= sizeof(Header) + capacity(p);
    --s->malloc_count;
    free((Header *)p - 1);
}

static void *resize(JSMallocState *s, void *p, size_t n) {
    if (!n) {
        release(s, p);
        return NULL;
    }
    const size_t limit = s->malloc_limit < HEAP_MAX ? s->malloc_limit : HEAP_MAX;
    const size_t retained = s->malloc_size - (p ? sizeof(Header) + capacity(p) : 0);
    if (retained + sizeof(Header) > limit || n > limit - retained - sizeof(Header))
        return NULL;
    const int fresh = !p;
    Header *block = realloc(p ? (Header *)p - 1 : NULL, sizeof(Header) + n);
    if (!block) return NULL;
    block->size = n;
    s->malloc_size = retained + sizeof(Header) + n;
    s->malloc_count += fresh;
    return block + 1;
}

static void *allocate(JSMallocState *s, size_t n) {
    return resize(s, NULL, n);
}

static const JSMallocFunctions allocator = { allocate, release, resize, capacity };

uint32_t wreck_buffer(void) {
    return (uint32_t)(uintptr_t)scratch;
}

uint32_t wreck_load(uint32_t bytes) {
    if (ctx || !bytes || bytes > SOURCE_MAX || memchr(scratch, 0, bytes)) return 0;
    JSRuntime *rt = JS_NewRuntime2(&allocator, NULL);
    if (!rt) return 0;
    JS_SetMemoryLimit(rt, HEAP_MAX);
    JS_SetMaxStackSize(rt, 64 * 1024);
    JSContext *c = JS_NewContextRaw(rt);
    if (!c) {
        JS_FreeRuntime(rt);
        return 0;
    }
    if (JS_AddIntrinsicBaseObjects(c) || JS_AddIntrinsicEval(c) ||
        JS_AddIntrinsicTypedArrays(c)) {
        JS_FreeContext(c);
        JS_FreeRuntime(rt);
        return 0;
    }

    // Only the trusted host fixture is evaluated. No module or I/O bindings.
    scratch[bytes] = 0;
    JSValue factory = JS_Eval(c, (const char *)scratch, bytes, "addon.js",
                              JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_STRICT);
    memset(scratch, 0, bytes);
    JSValue fn = JS_UNDEFINED;
    if (JS_IsFunction(c, factory)) {
        // The captured view aliases only the record in this store's static memory.
        JSValue record = JS_NewArrayBuffer(c, scratch, sizeof(WreckRequest), NULL, NULL, 0);
        if (!JS_IsException(record))
            fn = JS_Call(c, factory, JS_UNDEFINED, 1, &record);
        JS_FreeValue(c, record);
    }
    JS_FreeValue(c, factory);
    if (!JS_IsFunction(c, fn)) {
        JS_FreeValue(c, fn);
        JS_FreeContext(c);
        JS_FreeRuntime(rt);
        return 0;
    }
    ctx = c;
    tick = fn;
    return 1;
}

uint32_t wreck_exchange(uint32_t bytes) {
    if (!ctx || bytes != sizeof(WreckRequest)) return 0;
    JSValue result = JS_Call(ctx, tick, JS_UNDEFINED, 0, NULL);
    if (JS_IsException(result)) {
        JS_FreeValue(ctx, JS_GetException(ctx));
        return 0;
    }
    int ok = JS_IsBool(result) && JS_ToBool(ctx, result) == 1;
    JS_FreeValue(ctx, result);
    return ok ? sizeof(WreckReply) : 0;
}
