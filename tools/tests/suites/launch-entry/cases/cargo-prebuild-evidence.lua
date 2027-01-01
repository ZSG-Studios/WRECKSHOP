-- Drives the production Windows game-harness prebuild with stub processes.
-- A prebuild that stops must leave the caller its output, start and exit code.
function check(ctx,row,spec,work)
    assert(row.id=="cargo-prebuild-evidence" and spec.id==row.id and spec.kind==row.id,
        "wrong Cargo prebuild case")
    local json=import("core.base.json",{anonymous=true})
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local source=io.readfile(path.join(ctx.root,"tools/pipeline/domains/build/cargo.lua"))
    io.writefile(path.join(work,"cargo_prebuild_fixture.lua"),
        source.."\nfunction fixture(...) return with_game_harness(...) end\n")
    local module=import("cargo_prebuild_fixture",{rootdir=work,anonymous=true,nocache=true})
    local argv={"test","-p","wreckshop"}
    local executable=path.join(work,"out","wreckshop-0123456789abcdef.exe")

    local function artifact(note)
        local item={reason="compiler-artifact",manifest_path=path.join(ctx.root,"game/Cargo.toml"),
            target={name="wreckshop",kind={"bin"},src_path=path.join(ctx.root,"game/main.rs")},
            profile={test=true,opt_level="0",debug_assertions=true,overflow_checks=true},
            features={"client","default"},executable=executable,filenames={executable}}
        return json.encode(item).."\n"..json.encode({reason="build-finished",success=true,note=note}).."\n"
    end

    -- mode: "compile" fails with an exit code, "timeout" expires, "select" exits 0
    -- without a harness, "custody" fails in with_harness before the final command,
    -- "pass" reaches the final command.
    local function run(mode)
        local folder=path.join(work,mode)
        os.mkdir(folder)
        local seen={started=0,expired=0,exits={},commands=0}
        local options={stdout=path.join(folder,"cargo.stdout"),stderr=path.join(folder,"cargo.stderr"),
            started=function() seen.started=seen.started+1 end,
            expired=function() seen.expired=seen.expired+1 end,
            exited=function(code) table.insert(seen.exits,code) end}
        local env={cargo="cargo",files={write_record=function(file,record) json.savefile(file,record) end}}
        env.invoke=function(current,program,args,opt)
            local stdout=mode.." stdout\n"
            if mode=="pass" or mode=="custody" then stdout=artifact(mode.." stdout")
            elseif mode=="select" then stdout=json.encode({reason="build-finished",success=true,note=mode.." stdout"}).."\n" end
            io.writefile(opt.stdout,stdout)
            io.writefile(opt.stderr,mode.." stderr\n")
            if opt.started then opt.started() end
            if mode=="timeout" then
                if opt.expired then opt.expired() end
                raise("cargo failed to start, wait or finish before its deadline")
            end
            local code=mode=="compile" and spec.compileExit or 0
            if opt.exited then opt.exited(code) end
            if code~=0 then raise("cargo failed with status %d",code) end
            return io.readfile(opt.stdout),io.readfile(opt.stderr)
        end
        local private={
            harness=function() return path.directory(executable),{} end,
            with_harness=function(_,_,_,opt,action)
                if mode=="custody" then raise("private files lock is held") end
                return action(opt)
            end}
        local function command(opt)
            seen.commands=seen.commands+1
            if opt.started then opt.started() end
            if opt.exited then opt.exited(0) end
            return "","     Running unittests main.rs ("..executable..")\n"
        end
        local ok,reason=pcall(module.fixture,ctx,env,private,argv,folder,options,command)
        return ok,tostring(reason),seen,options
    end

    local function published(mode,options)
        assert(os.isfile(options.stdout) and os.isfile(options.stderr),mode..": prebuild stop lost caller output")
        assert(io.readfile(options.stderr):find(mode.." stderr",1,true) and
               io.readfile(options.stdout):find(mode.." stdout",1,true),mode..": caller output differs")
        for _,file in ipairs({options.stdout,options.stderr}) do
            assert(io.readfile(file)==io.readfile(file..".harness-prebuild"),mode..": caller output is not a full copy")
        end
    end

    local ok,reason,seen,options=run("compile")
    assert(not ok and reason:find("status "..spec.compileExit,1,true),"compile failure was not raised")
    published("compile",options)
    assert(seen.started==1 and seen.expired==0 and seen.commands==0,"compile: wrong callbacks")
    assert(#seen.exits==1 and seen.exits[1]==spec.compileExit,"compile: caller lost the exit code")
    local terminal=json.loadfile(options.stdout..".harness-prebuild-exit.json")
    assert(terminal.exit==spec.compileExit,"compile: prebuild terminal record differs")
    assert(os.isfile(options.stderr..".harness-prebuild"),"compile: original prebuild stream removed")

    ok,reason,seen,options=run("timeout")
    assert(not ok and reason:find("deadline",1,true),"timeout was not raised")
    published("timeout",options)
    assert(seen.started==1 and seen.expired==1 and #seen.exits==0,"timeout: caller lost the deadline")

    ok,reason,seen,options=run("select")
    assert(not ok and reason:find("Missing Cargo game harness",1,true),"missing harness was not refused")
    published("select",options)
    assert(#seen.exits==0 and seen.commands==0,"select: a zero exit was reported without tests")

    ok,reason,seen,options=run("custody")
    assert(not ok and reason:find("lock is held",1,true),"harness custody failure was not raised")
    published("custody",options)
    assert(seen.started==1 and #seen.exits==0 and seen.commands==0,"custody: wrong callbacks")

    ok,reason,seen=run("pass")
    assert(ok,"successful prebuild failed: "..reason)
    assert(seen.commands==1 and seen.started==1 and #seen.exits==1 and seen.exits[1]==0,
        "pass: start or exit reported twice")
    return true
end
