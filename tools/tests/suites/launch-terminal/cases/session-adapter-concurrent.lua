function run(ctx)
    local fixture=import("tools.tests.suites.launch-terminal.fixtures.session-adapter-rejoin",{rootdir=ctx.root,anonymous=true})
    return fixture.verify(ctx,"concurrent-same-player",{
        "start:Host:1",
        "barrier:Host:host-ready",
        "start:B:1",
        "barrier:B:variant-original-first-baseline",
        "barrier:B:original-holds-after-entry",
        "start:BClean:2",
        "barrier:BClean:replacement-attempt",
        "barrier:Host:overlap-retired-old-generation",
        "barrier:BClean:replacement-first-baseline",
        "barrier:Host:single-generation-effect",
        "barrier:BClean:variant-replacement-final-recipient",
        "stop:B:CleanIfRunning",
        "stop:BClean:Clean",
        "stop:Host:Clean",
    })
end
