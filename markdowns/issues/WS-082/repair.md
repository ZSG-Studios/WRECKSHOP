# Repair

[Overview](README.md)

Record retention separately from the full receipt-to-release interval. Keep retirements, mirrors, skips and claims alongside timing.

## Source changes

The historical `tools/wreckshop.ps1` launcher and retention helper were reviewed as a pair. In the adopted startup evidence the launcher was `5B67484E`, and the installed helper was `E182281ED0C01CADD52C9074D0A736FA0C63E6D844C50D6B78743C7FB65A1185`. The instrumentation separates inspect, order, recheck, removal, and remaining work. The exact repository location of the historical helper and its installed before-image are Unknown. ST48’s initial 2/40 startup failure remains historical; its separately approved recovery was 40/40 with a 13.482-second receipt-to-terminal interval.
