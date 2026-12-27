# WESL shader assets

Keep WESL source in the owning addon's `addons/<language>/<type>/shaders/`
directory, alongside `assets/` and the realm directories. This SDK directory
documents the convention. The movement examples contain no shader assets.

The [rendering design](../../markdowns/design.md) calls for the host to check
shader stages and resource needs before Bevy compiles and runs approved
effects on the GPU. Wasm gameplay would request effects through the host.

Shader requests, validation and GPU execution are planned. The current
[movement ABI](../abi/abi.h) exposes no shader calls, and
[worker checks](../../markdowns/wasm.md#worker-boundary) do not compile or test WESL.
