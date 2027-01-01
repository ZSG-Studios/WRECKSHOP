function check(ctx, work)
    local opts = {rootdir=ctx.root, anonymous=true}
    local compact = import("tools.pipeline.domains.build.compact", opts)
    local files = import("tools.pipeline.domains.build.files", opts)
    local fixtures = import("tools.pipeline.domains.build.target_fixtures", opts)
    local private = import("tools.pipeline.domains.build.private_files", opts)
    local definition = "tools/pipeline/domains/build/compact.lua"
    local target = "x86_64-pc-windows-gnullvm"
    local root = path.join(work, "checkout")
    local fixture = {root=root, host="windows", target="windows", host_arch="x86_64", target_arch="x86_64",
                     cancelled=ctx.cancelled}
    local env = {output=path.join(root, ".data/build"), target_triple=target, exe_suffix=".exe", files=files}
    for _, relative in ipairs({definition, "tools/pipeline/core/data.lua"}) do
        local dest = path.join(root, relative)
        files.directory(path.directory(dest))
        os.cp(path.join(ctx.root, relative), dest)
        assert(files.file_hash(dest) == files.file_hash(path.join(ctx.root, relative)), "Fixture source copy differs")
    end

    local directory = path.join(root, ".data/build/live/compact-dev")
    local publication = path.join(directory, "publication.json")
    local server = path.join(directory, "server", "wreckshop.exe")
    local client = path.join(directory, "client", "wreckshop.exe")
    local worker = path.join(directory, "server", "wreckshop-worker.exe")
    assert(compact.root(fixture, env) == directory, "Wrong compact publication root")
    files.directory(path.directory(server))
    files.directory(path.directory(client))

    local function mark(letter) return string.rep(letter, 64) end
    local generation = "0123456789abcdef0123456789abcdef"
    local function link(role, package, sha, server_features)
        local output = path.join(directory, "targets", generation, role)
        local args = {"rustc", "--locked", "--offline", "-p", package, "--bin", package,
                      "--target", target, "--target-dir", output, "--profile", "dev",
                      "--message-format=json-render-diagnostics"}
        if server_features then
            args[#args+1] = "--no-default-features"
            args[#args+1] = "--features"
            args[#args+1] = "server"
        end
        args[#args+1] = "--"
        args[#args+1] = "-C"
        args[#args+1] = "strip=debuginfo"
        return {sha256=sha, stdoutSha256=mark("E"), stderrSha256=mark("F"),
                executable=path.join(output, target, "debug", package .. ".exe"), arguments=args}
    end
    local helper = mark("D")
    local inputs = mark("1")
    local receipt = {role="server", policy="compact-dev", trial=false, target=target, features="server",
                     inputsSha256=inputs, program=mark("A"), worker=mark("C")}
    local receipt_path = server .. ".build.json"
    files.write_record(receipt_path, receipt)
    local original_receipt = files.file_hash(receipt_path)
    local record = {
        schema=1, policy="compact-dev", target=target, inputsSha256=inputs, generation=generation,
        producerSha256=files.file_hash(path.join(root, definition)),
        toolchain={cargoSha256=mark("2"), compilerSha256=mark("3"), linkerSha256=mark("4")},
        roles={
            server={programSha256=mark("A"), workerSha256=mark("C"), helperSha256=helper,
                    receiptSha256=original_receipt},
            client={programSha256=mark("B"), helperSha256=helper, receiptSha256=mark("5")}
        },
        links={server=link("server", "wreckshop", mark("A"), true),
               client=link("client", "wreckshop", mark("B")),
               worker=link("worker", "wreckshop-worker", mark("C"))}
    }
    local function publish()
        files.write_record(publication, record)
        return files.file_hash(publication)
    end
    local pin = publish()

    local read, images = compact.read(fixture, env, pin)
    assert(read.generation == generation and read.inputsSha256 == inputs and
           read.roles.server.receiptSha256 == original_receipt and
           images.server == server and images.client == client and images.worker == worker,
           "Wrong pinned compact publication result")
    compact.recheck(fixture, env, pin)

    local linux = table.copy(fixture)
    linux.host = "linux"
    fixtures.refuse(function() compact.read(linux, env, pin) end, "Compact roles require primary Windows x86_64")
    local slotted = table.copy(fixture)
    slotted.slot = "fixture"
    fixtures.refuse(function() compact.read(slotted, env, pin) end, "Compact roles require primary Windows x86_64")
    fixtures.refuse(function() compact.read(fixture, env, nil) end, "Missing ordinary pinned compact data")
    fixtures.refuse(function() compact.read(fixture, env, mark("0")) end, "Compact data differs from its pin")
    fixtures.refuse(function() private.role(fixture, env, server, helper) end,
                    "Role publication policy requires explicit selection")

    local selected = table.copy(env)
    selected.compact_role_publication_sha256 = pin
    fixtures.refuse(function() compact.roles(fixture, selected, mark("0")) end,
                    "Conflicting compact publication selections")
    local ordinary_server = path.join(env.output, "live", "server", "wreckshop.exe")
    fixtures.refuse(function() private.role(fixture, selected, ordinary_server, helper) end,
                    "Unexpected compact role path")

    receipt.inputsSha256 = mark("6")
    files.write_record(receipt_path, receipt)
    fixtures.refuse(function() compact.read_pinned(fixture, selected, receipt_path, original_receipt) end,
                    "Compact data differs from its pin")
    local changed_receipt = files.file_hash(receipt_path)
    fixtures.refuse(function() private.role(fixture, selected, server, helper) end,
                    "Compact role receipt differs from the reviewed publication")

    -- Renew the record pin deliberately to isolate internal mixing from a stale pin.
    record.roles.server.receiptSha256 = changed_receipt
    local mixed_receipt = publish()
    selected.compact_role_publication_sha256 = mixed_receipt
    fixtures.refuse(function() private.role(fixture, selected, server, helper) end,
                    "Compact role receipt differs from the reviewed publication")
    fixtures.refuse(function() compact.recheck(fixture, env, pin) end,
                    "Compact publication changed during verification")

    record.links.worker.sha256 = mark("7")
    local mixed_worker = publish()
    fixtures.refuse(function() compact.read(fixture, env, mixed_worker) end,
                    "Compact link evidence differs from its role set")
    record.links.worker.sha256 = mark("C")
    record.roles.client.helperSha256 = mark("8")
    local mixed_helper = publish()
    fixtures.refuse(function() compact.read(fixture, env, mixed_helper) end, "Inconsistent compact role set")
    record.roles.client.helperSha256 = helper
    record.inputsSha256 = inputs
    record.generation = nil
    local missing_generation = publish()
    fixtures.refuse(function() compact.read(fixture, env, missing_generation) end, "Invalid compact publication identity")
    record.generation = generation

    local original_executable = record.links.worker.executable
    record.links.worker.executable = path.join(directory, "targets", string.rep("f", 32),
                                              "worker", target, "debug", "wreckshop-worker.exe")
    local foreign_executable = publish()
    fixtures.refuse(function() compact.read(fixture, env, foreign_executable) end,
                    "Compact link evidence differs from its role set")
    record.links.worker.executable = original_executable

    local server_arguments = record.links.server.arguments
    local final_option = server_arguments[#server_arguments]
    server_arguments[#server_arguments] = "strip=symbols"
    local changed_arguments = publish()
    fixtures.refuse(function() compact.read(fixture, env, changed_arguments) end, "Unexpected compact Cargo argument")
    server_arguments[#server_arguments] = final_option

    local producer_bound = publish()
    compact.read(fixture, env, producer_bound)
    local producer = path.join(root, definition)
    local original = assert(io.readfile(producer, {encoding="binary"}), "Fixture source missing")
    io.writefile(producer, original .. "\n-- changed fixture copy\n", {encoding="binary"})
    fixtures.refuse(function() compact.read(fixture, env, producer_bound) end, "Invalid compact publication identity")
    return true
end
