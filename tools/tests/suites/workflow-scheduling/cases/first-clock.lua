function run(t)
    -- Both instants are UTC. Convert these dates in January directly, without local timezone rules.
    local function seconds(text)
        local day, hour, minute, second = text:match("^2001%-01%-(%d%d)T(%d%d):(%d%d):(%d%d)Z$")
        return ((tonumber(day) * 24 + tonumber(hour)) * 60 + tonumber(minute)) * 60 + tonumber(second)
    end
    local answer = t.api.resolve(t.view, t.sample(), t.ledger)
    local clocks = {[t.failure] = t.firstUtc}
    local pin = t.api.pin("S7-A|" .. t.firstUtc .. "|held-before-command|0")
    local elapsed = seconds("2001-01-02T00:01:05Z") - seconds(clocks[answer.Failure])
    return pin == t.failure and answer.Failure == t.failure and elapsed == 125
end
