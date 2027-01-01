# Repair

[Overview](README.md)

Test Infrastructure moved selected lease binding ahead of fixture writes and added fresh destination and ownership checks before receipt publication in [guest-timeout.lua](../../../tools/tests/suites/discovery/cases/guest-timeout.lua). The repair keeps the ordinary discovery path separate and preserves the existing Backlog timeout lease. The selected successor's offline helper inputs corrected the earlier missing dependency.

## Source changes

The applied fixture source is [tools/tests/suites/discovery/cases/guest-timeout.lua](../../../tools/tests/suites/discovery/cases/guest-timeout.lua). Warden recorded historical installed identity `7E6DD117`. Public checkpoint `dca92ed003215a5b0d636b6ec38d0a2bb7827043` contains blob `6299840380c851157259e78c2c7c8318ab31878e` at that path. The checkpoint places `before_write` calls at the copied executable, case directory, worker script and result receipt boundaries. It is a public reference for the applied ordering, not the historical preimage. The exact pre-repair script digest is unknown.
