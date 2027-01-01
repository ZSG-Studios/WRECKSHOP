local filters = {
    ["inherited-selected-original-a-and-b-close-cleanly"] = "steady_initial::inherited_tests::inherited_selected_original_a_and_b_close_cleanly",
    ["inherited-default-remains-nul-and-closes-cleanly"] = "steady_initial::inherited_tests::inherited_default_remains_nul_and_closes_cleanly",
    ["inherited-invalid-nomination-refuses-and-closes-cleanly"] = "steady_initial::inherited_tests::inherited_invalid_nomination_refuses_and_closes_cleanly",
    ["fixed-original-variants-and-default"] = "steady_initial_protocol::tests::fixed_original_variants_and_default",
    ["crossed-invalid-and-trailing-fields-refuse"] = "steady_initial_protocol::tests::crossed_invalid_and_trailing_fields_refuse",
    ["ordinary-native-modes-do-not-consume-selected-metadata"] = "steady_initial::tests::ordinary_native_modes_do_not_consume_selected_metadata",
    ["stream-publication-original-open-snapshot"] =
        "streams::stream_publication::stream_publication_keeps_the_original_open_snapshot",
    ["stream-publication-existing-pending-refusal"] =
        "streams::stream_publication::stream_publication_refuses_to_reuse_a_pending_file",
    ["observation-failure-job-accounting-on-drain-failure"] =
        "observation_failure::observation_failure_keeps_job_accounting_when_drain_fails",
    ["observation-failure-first-error-precedence"] =
        "observation_failure::observation_failure_does_not_substitute_a_stop_error_for_the_first_error",
    ["observation-failure-unavailable-job-accounting"] =
        "observation_failure::observation_failure_leaves_unavailable_job_accounting_absent",
    ["windows-census-accepts-confirmed-exit-after-image-denial"] = "windows_census::windows_census_accepts_confirmed_exit_after_image_denial",
    ["windows-census-refuses-unproved-exit-after-image-denial"] = "windows_census::windows_census_refuses_unproved_exit_after_image_denial",
    ["role-hold-refuses-writes"] = "hold_custody::hold_refuses_writes_while_held",
    ["role-hold-refuses-unowned-input"] = "hold_custody::hold_refuses_inputs_it_cannot_own",
    ["role-hold-reports-added-input"] = "hold_custody::hold_reports_an_added_input",
    ["role-hold-releases-without-launcher"] = "hold_custody::hold_releases_when_its_launcher_is_gone",
    ["role-hold-keeps-running-image-startable"] = "hold_custody::hold_keeps_a_running_image_startable"
}

function check(ctx, row, spec, work)
    local filter = assert(filters[row.id], "Unexpected stream publication case")
    local source_name = assert(filter:match("([^:]+)$"), "Missing native stream test name")
    assert(spec.source == "tools/pipeline/domains/launch/native/src/cases/" .. source_name .. ".rs",
           "Wrong physical native stream test source")
    assert(spec.filter == filter and ctx.host == "windows" and ctx.target == "windows" and
           ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64" and ctx.offline == true and
           not ctx.slot and not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
           "Expected a primary offline Windows x64 stream publication case")
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local e = import("tools.pipeline.core.build",opts).env(ctx)
    local cargo = import("tools.pipeline.domains.build.cargo",opts)
    local source = path.join(ctx.root,"tools/pipeline/domains/launch/native")
    local manifest = path.join(source,"Cargo.toml")
    local target = path.join(path.directory(ctx.work_dir),"nt")
    local argv = {"test","--offline","--locked","--manifest-path",manifest,"--target",e.target_triple,
                  "--target-dir",target,"--message-format=json-render-diagnostics","--bin","wreckshop-launch",
                  "--",filter,"--exact","--test-threads=1"}
    local stdout, stderr = cargo.invoke(ctx,e,argv,{timeout=180000,curdir=ctx.root,
        stdout=path.join(work,"cargo.stdout"),stderr=path.join(work,"cargo.stderr")})

    local artifact, finished, passed, summary
    for line in stdout:gmatch("[^\r\n]+") do
        if line:sub(1,1) == "{" then
            local event = data.decode(line,"launch native test Cargo event")
            if event.reason == "compiler-artifact" and type(event.executable) == "string" and
               event.target.name == "wreckshop-launch" then
                assert(not artifact and event.profile.test == true and table.concat(event.target.kind,",") == "bin" and
                       path.absolute(event.target.src_path) == path.join(source,"src/main.rs") and
                       path.absolute(event.manifest_path) == manifest,"Wrong native stream test harness")
                artifact = path.absolute(event.executable)
                local debug_root = path.join(target,e.target_triple,"debug")
                local relative = path.relative(artifact,debug_root):gsub("\\","/")
                local directory_hash, executable_hash = relative:match(
                    "^build/wreckshop%-launch/(%x+)/out/wreckshop_launch%-(%x+)%.exe$")
                assert(directory_hash and executable_hash == directory_hash and
                       path.absolute(relative,debug_root) == artifact and os.isfile(artifact) and not os.islink(artifact),
                       "Native stream harness outside its pinned Cargo target layout")
                for _, folder in ipairs({target,path.join(target,e.target_triple),debug_root,
                    path.join(debug_root,"build"),path.join(debug_root,"build/wreckshop-launch"),
                    path.join(debug_root,"build/wreckshop-launch",directory_hash),path.directory(artifact)}) do
                    assert(os.isdir(folder) and not os.islink(folder),"Linked or missing native stream harness ancestor")
                end
            elseif event.reason == "build-finished" then
                assert(not finished and event.success == true,"Missing successful native test compile")
                finished = true
            end
        elseif line:match("^test .+ %.%.%. ") then
            assert(not passed and line == "test " .. filter .. " ... ok","Unexpected native stream test result")
            passed = true
        elseif line:match("^test result:") then
            assert(not summary and line:match("^test result: ok%. 1 passed; 0 failed; 0 ignored; 0 measured; %d+ filtered out;"),
                   "Expected exactly one passing native stream test")
            summary = true
        end
    end
    assert(artifact and finished and passed and summary,"Missing original native stream test evidence")
    return {result="pass",filter=filter,exitCode=0,executed=1,arguments=argv,
            harnessSha256=e.files.file_hash(artifact),stdoutSha256=e.files.digest(stdout),stderrSha256=e.files.digest(stderr)}
end
