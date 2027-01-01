# Repair

[Overview](README.md)

2026-12-30 — Rename the variable that shadows the read-only shell home value. Keep the parser independent of the unavailable bytecode import and verify the installed parser inputs before launch. The first wrapper passed syntax checks despite the assignment conflict.

## Original failure

PL5 assigned a local variable whose name collided with read-only HOME under PowerShell case folding. The wrapper failed before starting Xmake. PL5R 18EDD1E7 cleared that collision but its parser import required unavailable LuaJIT support. It parsed zero files (C4FF87F3). PL5S stopped before launch at the seven-pin preflight.

## Applied changes

Applied to the verification tooling used for PL5T. Wrapper DE49B13D line 97 used a local name colliding with HOME. Revision 18EDD1E7 removed that assignment conflict. Manifest 95D8FA85 → 94580759 removed the LuaJIT bytecode dependency and added seven import, environment, I/O and UTF-8 modules. Five source digests were then refreshed for ABB17DCF. The successful runner 282B9D509340A88F402709343F56D443536A02343BDED9F2263E710E84EA7520 and driver FD8ACF5E used all ten reviewed inputs, including the importer and two I/O inputs omitted at PL5S. Public repository paths and a tracked commit for these operational scripts are Unknown.
