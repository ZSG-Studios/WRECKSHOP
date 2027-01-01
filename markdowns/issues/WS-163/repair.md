# Repair

[Overview](README.md)

Tooling & Builds kept selected-slot offline setup intact and used a separately admitted isolated first-download route. The qualification relied on an empty setup root and verified downloads, rather than seeding tools from the primary cache. The worker build and execution were explicitly separate.

## Qualified source

The ordinary run used revision `6cef49121fcd8ecf90af07955b5f891440577411` with input plan `379C437B`. [installation.lua](../../../tools/pipeline/domains/build/installation.lua) owns the `cold_root` selection and setup handoff. It requires the explicit Windows x64 first-download selection and allocates a fresh isolated root. The [layout control](../../../tools/tests/suites/layout/cases/cold-bootstrap-root.lua) checks the selection restrictions, fresh allocation and retention of the earlier fixture. These paths identify the applied route. A standalone source patch identity for the first version of that route is Unknown. The ordinary proof used the already integrated route with no new tools or Cargo population.
