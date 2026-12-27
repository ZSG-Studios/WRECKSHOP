# WESL shader assets

The planned [package model](../../markdowns/plan/packages.md#one-package-model)
places WESL source in `shaders/` relative to the owning package root. A
scripted game or addon can ship those assets alongside its Wasm gameplay.
A source-only effect pack uses the same convention and needs no guest
language, gameplay entry or stub module. Declare the shader, its stable
asset ID and its source dependencies in the package.

To reuse an effect pack, declare its release and reference its public shader
or preset ID. Select the dependency through the ordinary project profile.
The standard loader resolves the pack in preview and in the installed game.
Wasm gameplay requests the effect through the public ABI, and Bevy compiles
and runs it after the host checks its stages and resource needs.
[S4](../../markdowns/plan/acceptance.md#graphics) checks the source-only pack
with zero guests. [REL-01](../../markdowns/plan/acceptance.md#release-and-compatibility)
compares the source identity and observable effect in preview and the stock
installed game.
Only the scripted game's gameplay needs a guest for this use.

Shader packaging, requests, validation and GPU execution are planned. The current
[movement ABI](../abi/abi.h) exposes no shader calls, and
[worker checks](../../markdowns/wasm.md#worker-boundary) do not compile or test WESL.
