function run(t)
    local f = t.fixture("source_fixtures")
    local changed = f.moved:gsub("00:02 UTC", "00:03 UTC", 1)
    return f.reconciles("terminal-evidence", t.api.view(changed, 7))
end
