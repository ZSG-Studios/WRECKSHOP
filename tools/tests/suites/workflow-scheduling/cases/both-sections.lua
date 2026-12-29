function run(t)
    local delta = t.api.compare(t.view, t.changed())
    return delta.WorkflowChanged and #delta.Tasks == 1 and delta.Tasks[1] == "S7-D"
end
