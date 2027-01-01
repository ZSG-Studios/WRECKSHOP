# Verification

[Overview](README.md)

2027-01-01 UTC. The retained original demonstrates incorrect failure attribution. The focused Windows `launch-terminal` assertions must verify corrected reporting and preserved cleanup behavior on reviewed current inputs. A passing result is not yet available.


## Focused Windows teardown verification · 2027-01-01

On the independently reviewed postimages of status.lua (5F78CCE1), reason.lua (393DA336), and terminal_checks.lua (663E3E02), the released syntax-only Xmake check compiled 3/3 files without executing their bodies. The outer receipt was 28A81D2A and the matching report was D5B62C1A. The released Windows x64 offline batch 3A20E4C4-2902-4593-8B40-092C0F4E1D30 passed all four registered launch-terminal selections: clean-teardown, stream-disposal-continues, image-disposal-withholds-release, and finalizer-throw-withholds-release. Aggregate BF4E3F16 and outer terminal E144BE03 matched the selected inputs. All four selection receipts bound the three reviewed source files and the same unchanged 173-input freeze. Both outer terminals recorded exit 0, drained streams, empty stderr and zero windows.

The shared controls demonstrated that an incomplete provider report followed by a throw and explicit release refusal keep aggregate release false with the provider-specific reason. A genuine image-disposal failure and an exception without an incomplete provider report retain their separate dispositions. The original primary failure remains first, cleanup proceeds, and raw provider exception text is absent from the public result. The positive release path and cleanup-only reason classification also passed.

Original failed EarlyMovement 19EEE199 and launcher result 938CE4FF remain retained. This verifies the scoped reporting correction offline. A fresh live B admission and clean worker/provider completion remain separately tracked under WS-170 and WS-303 as applicable.
