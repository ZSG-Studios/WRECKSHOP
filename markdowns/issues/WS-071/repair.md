# Repair

[Overview](README.md)

Shared aligned the terminal projection with the ordered authority journal and the final lane commit. A pre-stop read needs the complete original ordered prefix; it makes no closed-authority claim. A post-stop read needs the matching complete footer and terminal metadata. Release QA matched the reviewed projection and terminal reader revisions D6FE6F8E and A9F69FB8.

## Source changes

The integrated synthetic projection retained the 20-file review inventory at D6FE6F8E and the terminal reader at A9F69FB8. The projection requires a unique final lane commit before the terminal row. The maintained [trial finish projection](../../../tools/pipeline/domains/gameplay/trial/finish.lua) and [closed authority reader](../../../tools/pipeline/domains/launch/trial_authority.lua) show the separate read boundaries. Exact before/after digests for individual historical script files are Unknown. The reviewed integration covered inert readers.
