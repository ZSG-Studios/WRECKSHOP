# Repair

[Overview](README.md)

2027-01-01 · Applied to local main based on revision `eb71d7399093866ad031a41db1519c8a158bf0cc`. The [Astro content loader](../../../website/src/content.config.ts) loads `index.md` and `guides/**/*.md`. The native snapshot recursively visits the declared input roots and stages only the website and document entries from that snapshot. The receipt consumer expands and hashes the listed inputs and checks the exact ordered roots.

| Source | Before Git blob at eb71d739 | Installed SHA-256 |
| --- | --- | --- |
| [Native website producer](../../../tools/pipeline/domains/build/lifecycle-native/src/website.rs) | `b9dc31def0efcaa3fe41e51120446d307879afac` | `73ED53AA33483446F8D14141EF10ACE6A23D284D10B7B557C092F2A7528ABC21` |
| [Native output verifier](../../../tools/pipeline/domains/build/consumers_native/src/outputs.rs) | `13d9aae4157a01e3333ad1a51c2cd9c5caa27ba8` | `71872F4225B76F5AB9F0FE3C015B65929D0C76E733466673D315C27310FB085F` |

Both lists replace `"documents"` immediately after `"website/src"` with `"documents/index.md","documents/guides"`. The guide subtree stays intact for recursive discovery. [The repository documentation index](../../../documents/README.md) stays readable in its existing location. The [offline build entry](../../../tools/pipeline/domains/build/website.lua) still uses the same npm, Astro and output checks.
