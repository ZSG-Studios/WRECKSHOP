# Repair

[Overview](README.md)

## 2027-01-01 · Implementation

The repair keeps observed process exit, stream drainage and job accounting independently reportable. A missing observation cannot establish exit on its own, and failures retain the first error.

## Applied changes

The accepted Windows observer was `tools/pipeline/backends/windows/launch.rs` at `173BF0990A38A8DBF578C7FC643DD102D4377D127BD774E5E901A9969722B99D`. The readback also joins `tools/pipeline/domains/launch/process.lua` at unchanged `E5ED94C6`. The observer uses positive owned-job exit and accounting evidence before accepting an unavailable post-exit image. The exact prior observer source hash is Unknown in the closure consulted here.
