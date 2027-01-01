function check(ctx,row,spec,work)
    assert(row.id=="full-data-normal-ack-drain","wrong native Full-data selector")
    local unit=import("tools.tests.suites.launch-entry.units.full-data-native-lifecycle",{rootdir=ctx.root,anonymous=true})
    return unit.run(ctx,row,spec,work)
end
