function run(t)
    local delta = t.api.compare(t.view, t.api.view(t.queue, 7))
    return not delta.Reconcile and not delta.WorkflowChanged and not delta.Rebalance and #delta.Tasks == 0
end
