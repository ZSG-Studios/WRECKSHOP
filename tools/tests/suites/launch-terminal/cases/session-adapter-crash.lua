function run(ctx)
    local fixture=import("tools.tests.suites.launch-terminal.fixtures.session-adapter-rejoin",{rootdir=ctx.root,anonymous=true})
    return fixture.verify(ctx,"crash-rejoin-inside-timeout",{
        "start:Host:1",
        "barrier:Host:host-ready",
        "start:A:1",
        "barrier:A:variant-a-first-baseline",
        "start:B:1",
        "barrier:B:variant-original-first-baseline",
        "barrier:B:original-holds-after-entry",
        "stop:B:Crash",
        "start:BClean:2",
        "barrier:BClean:replacement-attempt",
        "barrier:Host:replacement-retired-old-peer-before-timeout",
        "barrier:BClean:replacement-first-baseline",
        "barrier:BClean:replacement-moves-once",
        "stop:BClean:Clean",
        "stop:A:Clean",
        "stop:Host:Clean",
    })
end
