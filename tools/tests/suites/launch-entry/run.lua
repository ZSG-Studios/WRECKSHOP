function run(ctx)
    local opts = {rootdir=ctx.root,anonymous=true}
    local maps = import("tools.pipeline.domains.launch.maps",opts)
    assert(ctx.name == "launch-entry" and maps.empty(ctx.inputs), "launch-entry takes no external inputs")
    local suite = import("tools.pipeline.domains.launch.suite",opts)
    local checks = import("tools.pipeline.domains.launch.entry_checks",opts)
    local directory_case = "private-helper-directory-original"
    local directory_source = "tools/tests/suites/launch-entry/cases/" .. directory_case .. ".lua"
    local cost_case = "role-verification-cost"
    local binding_case = "private-helper-binding-cost"
    local held_case, holder_case = binding_case .. "-held", "role-input-holder-native"
    local release_case = "private-helper-release-stages"
    local full_data_cases = {
        ["full-data-normal-ack-drain"]=true,
        ["full-data-ready-eof-drain"]=true
    }
    local scoped_case = ctx.cases[1] and ctx.cases[1].id
    local native_case = ctx.scope == "suite" and directory_case or scoped_case
    if native_case == directory_case or native_case == cost_case or native_case == binding_case
            or native_case == held_case or native_case == holder_case or native_case == release_case
            or full_data_cases[native_case] then
        assert(ctx.host == "windows" and ctx.target == "windows" and
               ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64" and
               ctx.offline == true and not ctx.slot and not ctx.data_root and
               not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
               native_case .. " requires primary offline Windows x86_64")
    end
    return suite.run(ctx,41,function(ctx,row,spec,case_dir)
        if full_data_cases[row.id] then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/" .. row.id .. ".lua" and
                   spec.kind == "native-full-data-lifecycle", "Wrong native Full-data case source or kind")
            return import("cases." .. row.id,{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == "cargo-prebuild-evidence" or row.id == "ordinary-full-option-refusals"
                or row.id == "trial-helper-layouts" then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/" .. row.id .. ".lua",
                   "Wrong launch option case source")
            return import("cases." .. row.id,{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.native_source == "tools/tests/suites/launch-entry/fixtures/stream-publication-native.lua" then
            return import("fixtures.stream-publication-native",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == cost_case then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/role-verification-cost.lua",
                   "Wrong role verification cost case source")
            return import("cases.role-verification-cost",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == release_case then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/private-helper-release-stages.lua" and
                   spec.kind == "native-private-helper-release", "Wrong private helper release case source or kind")
            return import("cases.private-helper-release-stages",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == holder_case then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/role-input-holder-native.lua" and
                   spec.kind == "native-role-input-holder", "Wrong native input holder case source or kind")
            return import("cases.role-input-holder-native",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == binding_case or row.id == held_case then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/private-helper-binding-cost.lua" and
                   spec.kind == "production-private-binding-cost", "Wrong production binding cost case source or kind")
            return import("cases.private-helper-binding-cost",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == "host-ready-short-read" then
            assert(row.native_source=="tools/tests/suites/launch-entry/cases/host-ready-short-read.lua",
                "Wrong HostReady reader case source")
            return import("cases.host-ready-short-read",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == "active-stream-observation" then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/active-stream-observation.lua",
                   "Wrong active stream case source")
            return import("cases.active-stream-observation",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == "rapid-terminal-stream-drain" then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/rapid-terminal-stream-drain.lua",
                   "Wrong terminal stream case source")
            return import("cases.rapid-terminal-stream-drain",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == directory_case then
            assert(row.native_source == directory_source and spec.kind == "native-private-helper-directory",
                   "Wrong native directory case source or kind")
            return import("cases.private-helper-directory-original",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id == "pin-publication-requires-exact-pending-bytes" then
            assert(row.native_source == "tools/tests/suites/launch-entry/cases/pin-publication-requires-exact-pending-bytes.lua",
                   "Wrong native pin publication case source")
            return import("cases.pin-publication-requires-exact-pending-bytes",{rootdir=ctx.suite_dir,anonymous=true})
                .check(ctx,row,spec,case_dir)
        end
        if row.id~="daybreak-real-root-ancestry" then return checks.check(ctx,row,spec,case_dir) end
        assert(spec.kind=="real-daybreak-ancestry","real root fixture differs")
        local guard=import("tools.pipeline.domains.daybreak.path_guard",opts)
        local pcall=import("lib.lua.pcall",{anonymous=true})
        local function refused(file)
            local ok,err=pcall(guard.check,file,spec.refusal)
            assert(not ok and tostring(err):find(spec.refusal,1,true),"expected original ancestry refusal")
        end
        assert(path.is_absolute(case_dir),"absolute case directory required")
        local drive,rootKind
        if ctx.host=="windows" then
            assert(case_dir:match("^%a:[/\\]"),"case drive absent")
            drive=case_dir:sub(1,2).."/";rootKind="windows-drive"
        else
            assert(ctx.host=="linux" or ctx.host=="macos","unsupported native root host")
            drive="/";rootKind="posix-root"
        end
        local leaf=path.join(case_dir,spec.leaf)
        assert(not os.exists(leaf) and not os.islink(leaf),"fresh case file required")
        os.mkdir(path.directory(leaf));io.writefile(leaf,"original root regression\n")
        assert(os.isfile(leaf) and guard.check(leaf,spec.refusal)==true,"real ancestry did not reach root")
        assert(guard.check(drive,spec.refusal)==true,"real native filesystem root refused")
        refused(spec.relativeNegative)
        local target,linked=path.join(case_dir,spec.target),path.join(case_dir,spec.link)
        assert(not os.exists(target) and not os.exists(linked) and not os.islink(linked),"fresh link fixture required")
        os.mkdir(target);io.writefile(path.join(target,"original.txt"),"original link target\n")
        assert(os.isdir(target) and not os.islink(target) and
            os.isfile(path.join(target,"original.txt")),"directory-link-target-unavailable")
        -- Sandbox os.ln raises on failure and has no success return value.
        -- Keep native error text private; distinguish creation from observation.
        local created
        if ctx.host=="windows" then
            local fixture=import("tools.pipeline.backends.windows.ancestry_fixture",opts)
            created=pcall(fixture.junction,case_dir,target,linked)
        else
            created=pcall(os.ln,target,linked)
        end
        assert(created,"directory-link-creation-failed")
        assert(os.islink(linked),"directory-link-not-observed")
        assert(os.isdir(linked) and os.isfile(path.join(linked,"original.txt")),
            "directory-link-target-not-readable")
        refused(path.join(linked,"original.txt"))
        assert(guard.check(leaf,spec.refusal)==true,"negative control changed ordinary ancestry")
        return {result="pass",actualNativeRoot=true,nativeRootKind=rootKind,actualWindowsDriveRoot=ctx.host=="windows",ownedFile=true,relativeRefused=true,linkedAncestorRefused=true}
    end)
end
