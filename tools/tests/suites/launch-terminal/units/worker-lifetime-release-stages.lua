-- The two release refusals that need no published helper (WS-158): a registered
-- role with no terminal record, and a private directory whose removal cannot bind
-- the helper. No process is started and no build is read.
function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local connection=import("tools.pipeline.domains.daybreak.connection",opt)
    local e={envs={},host="windows",exe_suffix=".exe",target_triple="x86_64-pc-windows-gnullvm",
        files=import("tools.pipeline.domains.build.files",opt),rustc="rustc",linker="linker"}
    local work=path.join(ctx.work_dir,"release-stages")
    os.mkdir(work)
    local function session(name)
        local job={root=ctx.root,host="windows",work_dir=path.join(work,name),launch_record={},
            cancelled=function() return false end}
        os.mkdir(job.work_dir)
        return job,connection.open(job,e,path.join(work,"wreckshop.exe"),string.rep("A",64),os.mclock()+60000,
            {image=string.rep("B",64),receipt=string.rep("C",64)})
    end
    local function refused_at(job,object,stage)
        assert(not pcall(object.release),"release accepted at "..stage)
        local report=job.launch_record.daybreakConnectionRelease
        assert(report and report.stage==stage and report.status=="entered",
            "wrong release report: "..tostring(report and report.stage))
    end

    local job,object=session("terminal")
    local directory=path.join(job.work_dir,"A")
    os.mkdir(directory)
    io.writefile(path.join(directory,"running.json"),
        '{"schema":1,"pid":41,"capture":"' .. string.rep("a",32) .. '"}')
    object.expect("A")
    job.launch_record.processes={{capture=string.rep("a",32)}}
    assert(object.register({role="A",pid=41,directory=directory,
        image=path.join(work,"wreckshop.exe")})==true,"role registration refused")
    refused_at(job,object,"original-terminal-and-drain")

    job,object=session("removal")
    local private=path.join(job.work_dir,"connection")
    os.mkdir(private)
    refused_at(job,object,"original-directory-removal")
    assert(os.isdir(private),"refused release removed the directory")
    -- A refused release stays retryable.
    os.rmdir(private)
    assert(object.release()==true,"retried release refused")
    return true
end
