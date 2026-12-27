# WRECKSHOP website

The static site uses Astro, Starlight, Tailwind and Pagefind. Public pages
come from [documents](../documents/). Author the homepage in `index.md`
and task guides in `guides/`. The loader excludes the authoring README.
The site has no dependency on archived projects or their generated pages.

## Build on Windows x64

Use PowerShell 7.2+ from the checkout root. The [portable launcher](../tools/xmake.ps1)
provisions Xmake from the [pinned tool catalog](../tools/windows/packages.psd1)
and invokes `xmake ws` with project-local configuration and cache paths.
Run setup once to provision the pinned Node toolchain.

```powershell
.\tools\xmake.ps1 setup
.\tools\xmake.ps1 website
.\tools\xmake.ps1 --offline website
```

The first site build installs locked packages into an isolated run folder
with npm scripts disabled. Later offline runs use the local package cache.
Find the generated site in `.data/testing/website/build/<run>/dist/` and
the corresponding logs and validation receipt under the same subject.
The build checks the homepage, guide and search files. No deployment is
configured. A sitemap needs a confirmed public URL.

## Tooling plan

Use [Xmake](../xmake.lua) as the common entry point. Run
`.\tools\xmake.ps1 --help` for tasks and flags. The existing PowerShell launcher handles Windows
setup, build records and retention. Cargo owns Rust dependencies and
incremental compilation. Keep language-specific compilers in the tool
catalog. Plan native library management through Xmake for dependencies
outside Cargo. Verify each platform separately before claiming support or
build speed improvements.
