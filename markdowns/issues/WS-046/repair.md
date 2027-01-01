# Repair

[Overview](README.md)

2026-12-29. QA Evidence separated exact applied-input lineage checks from crash trace-scope handling and original Host checkpoint pointers. The owner type must be explicit null or a valid positive integer. Coercible strings independently reproduced before repair now refuse.

## Source changes

The historical installed reader was `tools/live/trace.ps1`, before `40568DA61995D710D2F9354E85B0104A746F43B6D708E1A5475B34EC7EB5415C` and after `0D270C13CEE18589A31608BDAB498A518E58C8C8DF6BB3D24BF6B7E2C39AB0F6`. The owner-typing candidate was `5AEB5442BD7E307AF0A176144E1D0C618DF8E77BDBB71C83BC862F8C2C50BDCF`. The exact reviewed combined delta was `2B9A0375C4364E329DA9EA220F32F760688A2649A408E2A0C1CAA3BB585649CE`. These are the historical source identities for the installed reader, not a current script or run command. The fix binds each new record to its original source and leaves the declared interrupted-worker tail to the separate worker reader.
