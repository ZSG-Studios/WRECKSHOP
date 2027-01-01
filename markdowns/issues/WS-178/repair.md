# Repair

[Overview](README.md)

## Original finding

Worker supervisor review found that readiness could publish at the deadline, pipe EOF could mask an observed child exit, and failure timing could include subsequent retirement.

## Correction

The supervisor distinguishes a real child exit from a pipe failure during idle, exchange and load. Readiness remains subject to the cutoff and the reported recovery interval starts at the original failure before retirement. Server independently reviewed the remaining three cases. The later ordinary schedule retains nine matching supervisor controls. The current supervisor source is 888F9567. Earlier evidence remains bound to its reviewed inputs.

## Implementation references

The public supervisor is `game/runtime/supervisor.rs`, current checked identity `888F95675CBE8573567482605CFFD4A70ECE68A2120D320A2761D76E4D473E4C`; the historical source review used `60720C01`. Related scripts are `tools/tests/suites/launch-terminal/units/worker-lifetime-positive.lua` and `tools/tests/suites/launch-terminal/units/worker-lifetime-failed-cleanup.lua`. The applied supervisor distinguishes observed child exit from generic pipe failure, preserves the readiness cutoff and takes the original failure time before retirement. The exact historical preimage is Unknown.
