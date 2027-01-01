-- This deliberately synthetic process record exercises the native proof reader.
-- It never launches Cargo and is never installed as verification history.
local bytes = import("core.base.bytes", {anonymous=true})

function check(f)
    local verifier = import("core.verification_resume",
                            {rootdir=path.join(f.ctx.root,"tools","pipeline"),anonymous=true})
    local run_dir = f.runner.workspace(f.root)
    local run = path.filename(run_dir)
    local suite = "native-rust-server"
    local id = "entry-absence-and-unsupported-or-mixed-shapes-use-actual-helper"
    local case_file = "cases/" .. id .. ".json"
    local descriptor_relative = "tools/tests/suites/" .. suite .. "/" .. case_file
    local installed_descriptor = path.join(f.ctx.root,descriptor_relative)
    local fixture_descriptor = path.join(f.root,descriptor_relative)
    assert(os.isfile(installed_descriptor) and not os.islink(installed_descriptor) and
           not os.exists(fixture_descriptor) and not os.islink(fixture_descriptor),
           "Native descriptor fixture requires an ordinary original and a fresh copy")
    local descriptor_sha = hash.sha256(installed_descriptor):upper()
    os.mkdir(path.directory(fixture_descriptor))
    os.cp(installed_descriptor,fixture_descriptor)
    assert(os.isfile(fixture_descriptor) and not os.islink(fixture_descriptor) and
           hash.sha256(fixture_descriptor):upper() == descriptor_sha,
           "Disposable native descriptor differs from the installed bytes")
    local descriptor = f.data.read(fixture_descriptor)
    local owner = "game/runtime/launch/protocol_deadline_startup.rs"
    local leaf_sha = hash.sha256(path.join(f.ctx.root,descriptor.source)):upper()
    local owner_sha = hash.sha256(path.join(f.ctx.root,owner)):upper()
    local pins = f.data.array({{path=descriptor.source,sha256=leaf_sha},{path=owner,sha256=owner_sha},
                               {path=descriptor_relative,sha256=descriptor_sha}})
    local case = {id=id,file=case_file,native_source=owner}
    local plan = {name=suite,scope="case",cases={case}}
    local work = path.join(run_dir,"1-" .. suite)
    local logs = path.join(work,"native-logs","rust-server")
    local native = path.join(work,"rust-server")
    local receipt = path.join(native,id)
    os.mkdir(logs)
    os.mkdir(receipt)
    local harness = path.join(work,"synthetic-harness.exe")
    local target = "x86_64-pc-windows-gnullvm"
    local selected = {id=id,file=case_file,filter=descriptor.filter,source=descriptor.source,
                      declaration=owner,sha256=leaf_sha,declaration_sha256=owner_sha}
    local row = f.registry.copy(selected)
    row.diagnostic = false
    io.writefile(harness, "Disposable native reader fixture, never executed")
    local harness_sha = hash.sha256(harness):upper()
    row.result,row.harness,row.harness_sha256 = "pass",harness,harness_sha
    f.data.write(path.join(receipt,"result.json"),row)
    f.data.write(path.join(native,"request.json"),{profile="server",scope="case",target=target,
        result="incomplete",inputs=leaf_sha,engine_sha256=owner_sha,harness_input_sha256=leaf_sha,
        cases=f.data.array({selected})})
    local args = {"test","--locked","--offline","--frozen","--profile","dev","--color","never",
        "--message-format=json","-p","wreckshop","--target",target,"--target-dir",work,
        "--bin","wreckshop","--no-default-features","--features","server"}
    local prebuild = f.registry.copy(args)
    table.insert(prebuild,"--no-run")
    table.join2(args,{"--","--exact","--test-threads=1",descriptor.filter})
    local command = path.join(logs,"command.json")
    f.data.write(command,{program="cargo.exe",executable_sha256=owner_sha,
        argv_sha256=hash.sha256(bytes(table.concat(args,"\0"))):upper()})
    f.data.write(path.join(logs,"started.json"),{started=true,start_time=1})
    f.data.write(path.join(logs,"exit.json"),{started=true,timed_out=false,start_time=1,
                                            finished=2,status=0,exit_code=0})
    f.data.write(path.join(logs,"stdout.log.harness-prebuild-exit.json"),
                 {command=f.data.array(prebuild),exit=0})
    f.data.write(path.join(logs,"private-files.json"),{target=target,sha256=owner_sha})
    for _, file in ipairs({"stdout.log.harness-prebuild","stderr.log.harness-prebuild","stderr.log"}) do
        io.writefile(path.join(logs,file), "")
    end
    local stdout = path.join(logs,"stdout.log")
    f.data.write(stdout,{reason="compiler-artifact",executable=harness})
    local content = io.readfile(stdout) .. "test " .. descriptor.filter .. " ... ok\n" ..
        "test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 1 filtered out; finished in 0.00s\n"
    io.writefile(stdout,content)
    local function capture(status)
        return verifier.native_case_proof(f.root,run,1,plan,case,pins,status)
    end
    local proof = capture("pass")
    assert(proof.kind == suite and proof.native.requestSha256 and proof.native.exitSha256 and
           proof.native.harnessSha256 == harness_sha, "Native typed proof lost its original bindings")
    f.fixtures.expect_error(function() capture("fail") end,
                           {"Missing native proof original", "settled assertion failure"})
    try {
        function()
            io.writefile(stdout,(content:gsub(" %.%.%. ok", " ... ignored")))
            f.fixtures.expect_error(function() capture("pass") end, {"Native output does not join"})
        end,
        finally {function() io.writefile(stdout,content) end}
    }
    local original = io.readfile(command)
    try {
        function()
            io.writefile(command,(original:gsub('"argv_sha256":"%x+"',
                                               '"argv_sha256":"' .. string.rep("0",64) .. '"')))
            f.fixtures.expect_error(function() capture("pass") end, {"argv disagrees"})
        end,
        finally {function() io.writefile(command,original) end}
    }
    assert(capture("pass").sha256 == proof.sha256, "Disposable native case original changed")
end
