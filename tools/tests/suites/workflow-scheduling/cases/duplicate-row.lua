function run(t)
    return t.reason("assignment-or-owner", t.sample(), t.api.view(t.duplicate(), 7), t.acknowledged)
end
