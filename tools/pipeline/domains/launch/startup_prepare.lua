-- The compatibility command has no externally supplied program or tree.
-- Snapshot the main client under this run's directory before releasing the build claim.
function client(ctx, process, data)
    assert(ctx.scope == "suite" and ctx.offline == true and ctx.cancelled() == false,
           "startup preparation requires an admitted offline suite")
    local declaration = path.join(ctx.root, "experiences/blank/tests/validation.toml")
    assert(os.isfile(declaration) and not os.islink(declaration)
           and io.readfile(declaration):trim() == 'suite = "startup"', "blank does not declare the startup suite")
    local cargo = import("tools.pipeline.domains.build.cargo", {rootdir=ctx.root, anonymous=true})
    local e = process.environment(ctx)
    local dir = path.join(ctx.work_dir, "client-build")
    assert(not os.exists(dir) and not os.islink(dir), "startup build evidence already exists")
    os.mkdir(dir)
    local function invoke(operation, extra)
        local args = {operation, "--locked", "--offline", "-p", "wreckshop", "--color", "never"}
        if e.explicit_target then
            table.insert(args, "--target")
            table.insert(args, e.target_triple)
        end
        if e.slot and operation == "build" then
            table.insert(args, "--target-dir")
            table.insert(args, e.output)
        end
        for _, value in ipairs(extra) do table.insert(args, value) end
        if e.slot then
            -- Keep the job cancellation callback active during the long Cargo
            -- operations. The supervisor checks Build's Cargo policy and
            -- toolchain, then owns the whole child tree and both log drains.
            table.insert(args,1,e.cargo)
            local capture = path.join(dir,operation)
            local row = process.run(ctx,{argv=args, cwd=ctx.root, dir=capture, timeout_ms=86400000,
                                         preparation=operation})
            for _,stream in ipairs({{"stdout.log",".log"},{"stderr.log",".err"}}) do
                local file = path.join(capture,stream[1])
                local saved = path.join(dir,operation .. stream[2])
                assert(not os.exists(saved) and not os.islink(saved),"Reused startup log")
                e.files.publish(file,saved,e.files.file_hash(file))
            end
            return row.stdout
        end
        return cargo.invoke(ctx, e, args, {stdout=path.join(dir, operation .. ".log"),
                                          stderr=path.join(dir, operation .. ".err")})
    end
    return e.files.exclusive(path.join(e.data, "locks/native-products.lock"), function()
        local log = invoke("build", {"--bin", "wreckshop", "--message-format=json-render-diagnostics"})
        local output = e.explicit_target and path.join(e.output, e.target_triple) or e.output
        local image = path.join(output, "debug", "wreckshop" .. e.exe_suffix)
        local found = false
        for line in log:gmatch("[^\r\n]+") do
            local item = data.decode(line, "startup Cargo output")
            if item.reason == "compiler-artifact" and item.target.name == "wreckshop"
                    and type(item.executable) == "string" then
                assert(not found and path.absolute(item.executable) == image
                       and path.absolute(item.target.src_path) == path.join(ctx.root, "game/main.rs"),
                       "unexpected startup client artifact")
                found = true
            end
        end
        assert(found and os.filesize(image) > 0, "missing built startup client")
        local digest = e.files.file_hash(image)
        local tree = invoke("tree", {"--prefix", "none", "--edges", "normal"})
        assert(tree:find("%S") and ctx.cancelled() == false, "missing or cancelled startup dependency tree")
        local private = path.join(dir, path.filename(image))
        e.files.publish(image, private, digest)
        data.write(path.join(dir, "inputs.json"), {
            target=e.target_triple, compiler=e.files.file_hash(e.rustc), linker=e.files.file_hash(e.linker),
            client=digest, dependencies=e.files.file_hash(path.join(dir, "tree.log"))
        })
        return {program={private}, dependencies={tree}, sha256=digest}
    end)
end
