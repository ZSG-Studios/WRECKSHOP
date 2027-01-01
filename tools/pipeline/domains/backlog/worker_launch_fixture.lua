-- Compile the std-only child with the same toolchain as the server harness.
local cases = {
    ["worker-launch-drops-selected-host-operand-on-initial-and-replacement"] = true,
    ["worker-launch-preserves-ordinary-environment-on-initial-and-replacement"] = true,
    ["worker-launch-selection-respects-platform-key-casing"] = true,
}

function binds(id)
    return cases[id] == true
end

local label = "ws310-launch-fixture"

function request(ctx, records)
    local ids = {}
    for _, row in ipairs(records) do
        if binds(row.id) then table.insert(ids, row.id) end
    end
    if #ids == 0 then return end
    return {cases=ids, process=path.join(ctx.work_dir, "native-logs", label),
            binding="worker-launch-fixture.json"}
end

function prepare(ctx, common, scope, triple, request)
    local env = common.build_env(ctx)
    assert(ctx.name == "native-rust-server" and ctx.host == "windows" and ctx.target == "windows" and
           ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64" and ctx.can_execute and ctx.offline and
           not ctx.slot and not ctx.data_root and triple == "x86_64-pc-windows-gnullvm",
           "Worker launch probe requires the qualified Windows server route")
    local compiler = common.program(ctx, "rustc")
    local linker = env.linker
    assert(compiler == env.rustc and linker and linker == env.lld and
           os.isfile(compiler) and not os.islink(compiler) and os.isfile(linker) and not os.islink(linker),
           "Worker launch probe toolchain differs from the server harness")

    local source = path.join(ctx.root, "tools/tests/suites/native-rust-server/fixtures/worker_launch_probe.rs")
    local source_sha256 = "9153D5C77702E34BD2C5611838174FA17BCA9DBC97915ABE0B4CD37E74186C47"
    assert(os.isfile(source) and not os.islink(source) and common.sha256(source) == source_sha256,
           "Worker launch probe source differs from the reviewed fixture")
    local directory = path.join(scope, "wf")
    local image = path.join(directory, "probe.exe")
    assert(not os.exists(directory) and not os.islink(directory), "Worker launch probe evidence already exists")
    env.files.directory(directory)
    local compiler_sha256, linker_sha256 = common.sha256(compiler), common.sha256(linker)
    local argv = {"--edition", "2024", "--target", triple, "--crate-name", "ws310_launch_probe",
                  "-C", "linker=" .. linker, "-C", "link-self-contained=yes",
                  "-C", "link-arg=-Xlink=-lldignoreenv", source, "-o", image}
    common.checked(ctx, "rustc", argv, label, {cwd=directory, timeout=60000})
    assert(os.isfile(image) and not os.islink(image) and os.filesize(image) > 0,
           "Worker launch probe did not produce its owned image")
    local proof = {
        source=source, source_sha256=source_sha256, image=image, image_sha256=common.sha256(image),
        compiler=compiler, compiler_sha256=compiler_sha256, linker=linker, linker_sha256=linker_sha256,
        target=triple, argv=argv, cases=request.cases, process=request.process,
        process_sha256=common.process_proof(request.process),
    }
    confirm(common, proof)
    return proof
end

function confirm(common, proof)
    assert(os.isfile(proof.image) and not os.islink(proof.image) and
           common.sha256(proof.image) == proof.image_sha256 and
           common.sha256(proof.source) == proof.source_sha256 and
           common.sha256(proof.compiler) == proof.compiler_sha256 and
           common.sha256(proof.linker) == proof.linker_sha256 and
           common.process_proof(proof.process) == proof.process_sha256,
           "Worker launch probe inputs, image or compiler receipt changed")
end
