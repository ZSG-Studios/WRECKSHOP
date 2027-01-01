-- Only a reviewed session provider can request these operations. The provider
-- owns the observations and credentials. The launcher owns each process it starts.
local pcall = import("lib.lua.pcall",{anonymous=true})
local maps = import("maps", {rootdir = os.scriptdir(), anonymous = true})
local role_order = import("role_order",{rootdir=os.scriptdir(),anonymous=true})
local reason = import("reason",{rootdir=os.scriptdir(),anonymous=true})

function supervise(ctx,process,input,provider,deadline,collect)
    local opts = {rootdir=ctx.root,anonymous=true}
    local status = import("tools.pipeline.domains.launch.status",opts)
    local data = import("tools.pipeline.core.data",opts)
    local initial_window = import("tools.pipeline.domains.launch.steady_initial_window",opts)
    local record = ctx.launch_record
    local started, ordered, active = {}, {}, {}
    local concurrent = input.mode == "RejoinVariant" and input.variant == "concurrent-same-player"
    local observer, observed, rejoin
    if input.mode == "RejoinVariant" then
        observer = import("tools.pipeline.domains.gameplay.session.rejoin_observer",opts)
        rejoin = import("tools.pipeline.domains.launch.rejoin",opts)
        observed = observer.begin(input.variant)
        ctx.rejoinObserved = observed
        record.rejoinObservations = observer.prefix(observed)
    end
    local contact = input.contact and import("tools.pipeline.domains.launch.contact",opts)
    local extended = input.trial or contact or input.mode == "Full" or input.mode == "Protocol" or input.mode == "RejoinVariant"
    local first, collection, host_selection
    local paired = provider.paired_readiness == true
    -- The one mode that runs without a Host (WS-184). Test the mode itself,
    -- never a missing Host.
    local hostless = input.mode == "PendingConnection"
    local paired_timing, pending_paired_timing
    local early_startup
    if input.mode == "EarlyMovement" and collect then
        early_startup = {clock="xmake-os.mclock-ms",deadlineMs=deadline,roleStarts={}}
        record.earlyStartup = early_startup
    end
    local trial = input.trial and import("tools.pipeline.domains.launch.trial_session",opts)
    local function fail(why)
        first = first or why
        raise("%s",why)
    end
    local function budget()
        if ctx.cancelled() then fail("Live session cancelled") end
        if os.mclock() >= deadline then fail("Session deadline expired") end
    end
    local function finish(role,early)
        local child = assert(active[role], "Missing active role")
        -- finish always attempts observation, cancellation and handle release.
        active[role] = nil
        local ok, result = pcall(child.handle.finish)
        local attempt = child.handle.attempt
        local terminal_pid = ok and result.pid or attempt.pid
        child.close_unresolved = (not ok and attempt.closed ~= true) or
            (child.pid ~= nil and terminal_pid ~= child.pid)
        if early then
            local marker = child.handle.child_exit()
            if marker and (not child.pid or marker.pid == child.pid) then
                local message = status.active_failure(role,{HasExited=true,ExitCode=marker.code},{})
                if not ok then message = message .. "; " .. (ctx.launch_failure or "Native role observation failed") end
                fail(message)
            end
        end
        if not ok then fail(ctx.launch_failure or "Native role observation failed") end
        return result
    end
    local function completed(child,wait)
        local marker = child.handle.child_exit()
        if not marker then
            local done = child.handle.poll(wait)
            marker = child.handle.child_exit()
            if not done and not marker then return false end
        end
        -- A protocol candidate may exit pending independent refusal. The old
        -- concurrent client may exit only after observed overlap at the frame.
        -- Neither exit counts until the ordered stop drains and verifies it.
        if child.may_exit and marker and marker.pid == child.pid then return true end
        local terminal = finish(child.role,true)
        fail(status.active_failure(child.role,{HasExited=true,ExitCode=terminal.code},{}))
    end
    local function check_peers(stopping)
        budget()
        for _, child in ipairs(ordered) do
            local role = child.role
            if active[role] and role ~= stopping and not completed(child,0) then
                local diagnostic = {category="active-observation"}
                local ok, problem = pcall(function()
                    local pumps = child.handle.log_status(child.pid,diagnostic)
                    assert(type(pumps) == "table" and #pumps == 2,"Incomplete stream observations")
                    return status.active_failure(role,{HasExited=false},pumps)
                end)
                if not ok or problem then
                    -- The readers can reach EOF just before the supervisor
                    -- observes an early child exit. Give its marker priority.
                    local wait = math.max(0,math.min(50,deadline-os.mclock()))
                    if not completed(child,wait) then
                        child.handle.attempt.activeLogFailure = diagnostic
                        fail(ok and problem or role .. " log capture failed")
                    end
                end
            end
        end
    end
    local function check() check_peers(nil) end
    local function prior(role,verdict)
        local child = assert(started[role],"Missing prior client")
        local proof = child.handle.attempt.stop
        assert(not active[role] and child.confirmed and proof and
               (proof.verdict == verdict or (role == "Incompatible" and proof.verdict == "observed-exit")),
               "Prior attempt has no confirmed terminal receipt")
    end
    local function check_paired_env(role,attempt,envs)
        if ctx.host ~= "windows" then return end
        local key = "WRECKSHOP_PAIRED_READY"
        local selected
        if attempt == 1 then
            if paired and (role == "A" or role == "B") then selected = "EarlyMovement:" .. role
            elseif hostless and role == "A" then selected = "A" end
        end
        local inherited = os.getenv(key)
        assert(not inherited or inherited == "","Paired readiness requires an original request environment")
        for name in pairs(envs or {}) do
            if name:upper() == key then
                assert(name == key,"Ambiguous paired readiness selector")
            end
        end
        assert((envs or {})[key] == selected,"Unexpected paired readiness selector")
    end
    local function start(role,attempt,channel)
        local early_timing
        if early_startup then
            early_timing = {attempt=attempt,controllerEnteredMs=os.mclock()}
            early_startup.roleStarts[role] = early_timing
        end
        local native_hash_timing
        if early_timing and input.compactRolePublicationSha256 then
            native_hash_timing = {}
            early_timing.nativeRoleHashTiming = native_hash_timing
        end
        local function timed_hashes(phase,action,...)
            if not native_hash_timing then return action(...) end
            local totals = {}
            native_hash_timing[phase] = totals
            return process.with_live_role_hash_timing(ctx,totals,action,...)
        end
        assert(not started[role],"Repeated role attempt")
        if hostless then assert(role == "A" and not started.Host,"PendingConnection starts only client A")
        elseif role ~= "Host" then assert(active.Host,"Missing active host") end
        check()
        record.phase = "verify-role-image"
        if role == "BClean" then
            if concurrent then
                local original = assert(active.B,"Missing original for overlap")
                observed.BeforeReplacementLive = original.handle.observe_client("before-replacement",original.pid)
                assert(observed.BeforeReplacementLive,"Original client not live at replacement start")
                check()
            else prior("B",input.mode == "Full" and "client-local-disconnect" or "crash-exit") end
        elseif role == "BCrash" then prior("BClean","crash-exit")
        elseif role == "B" and input.mode == "Protocol" then prior("Incompatible","protocol-local-exit")
        elseif role == "A" and input.mode == "Full" then prior("Blank","blank-local-exit") end
        if trial and role ~= "Host" then assert(host_selection,"Missing selected Host acceptance before client start") end
        -- Retain the last reached boundary even if the replacement never
        -- produces a header. This clock cannot be subtracted from native time.
        local timing
        if role == "BClean" or role == "BCrash" then
            timing = {role=role,attempt=attempt,clock="launcher-stopwatch",ticksPerSecond=1000,
                      requestEntered=os.mclock()}
            record.replacementTiming = record.replacementTiming or {}
            record.replacementTiming[role] = timing
        end
        if early_timing then early_timing.requestEnteredMs = os.mclock() end
        local request = timed_hashes("request",provider.request,role,attempt)
        if early_timing then early_timing.requestReturnedMs = os.mclock() end
        if timing then timing.requestReturned = os.mclock() end
        local verify_trial = trial and trial.prepare_request(input,role,request,host_selection)
        local steady_window_mode = initial_window.native_mode(ctx,input.mode,role,attempt,request,channel)
        local envs = request.envs
        check_paired_env(role,attempt,envs)
        local name = role == "Host" and "server" or "client"
        local image, expected = provider.images[name], input.pins.ArtifactSha256[name]
        if role == "Incompatible" then
            assert(input.mode == "Protocol" and type(provider.incompatible) == "string" and input.incompatible and
                   provider.incompatible ~= provider.images.client and input.incompatible ~= input.pins.ArtifactSha256.client,
                   "Missing distinct reviewed incompatible client")
            image, expected = provider.incompatible, input.incompatible
        end
        local verify_script
        local function verify(queued_image,queued_script,process_attempt)
            if early_timing then early_timing.verifyEnteredMs = os.mclock() end
            budget()
            input.verify()
            assert(queued_image == image and request.argv[1] == image and not os.islink(image),"Changed role image")
            if role == "Host" or role == "Incompatible" then
                local checked_image = hash.sha256(image):upper()
                assert(checked_image == expected,"Changed role image")
                if role == "Host" and input.mode == "EarlyMovement" then
                    process_attempt.checkedRole,process_attempt.checkedAttempt = role,attempt
                    process_attempt.checkedImageSha256 = checked_image
                    process_attempt.imageCheckedMs = os.mclock()
                end
            end
            if role == "Host" then
                local worker = provider.images.worker
                assert(path.directory(worker) == path.directory(image) and not os.islink(worker) and
                       hash.sha256(worker):upper() == input.pins.ArtifactSha256.worker, "Changed worker image")
            end
            -- Daybreak supplies the independent setup pin through its original
            -- role request. A captured digest alone cannot authorize a helper.
            local expected_helper = envs and envs.WRECKSHOP_PRIVATE_HELPER_SHA256
            assert(expected_helper and expected_helper == input.pins.PrivateHelperSha256,
                   "Role helper differs from the reviewed setup")
            local build = import("tools.pipeline.core.build",opts)
            if early_timing then
                early_timing.packageCheckEnteredMs = os.mclock()
                if role == "A" then early_startup.firstClientPackageCheckEnteredMs = early_timing.packageCheckEnteredMs end
            end
            local helper = build.private_role(ctx,process.environment(ctx),image,expected_helper)
            if role ~= "Incompatible" then
                assert(helper.receiptSha256 == input.pins.RoleBuildSha256[name],"Changed role package receipt")
            end
            if role ~= "Host" and role ~= "Incompatible" then
                -- private_role already matches the executable's actual hash
                -- to its receipt. Read those same pinned receipt bytes to
                -- join that check to the independent launch image pin.
                local receipt = image .. ".build.json"
                assert(os.isfile(receipt) and not os.islink(receipt),"Missing ordinary role package receipt")
                local raw = io.readfile(receipt,{encoding="binary"})
                local bytes = import("core.base.bytes",{anonymous=true})
                assert(hash.sha256(bytes(raw)):upper() == helper.receiptSha256,"Changed role package receipt")
                local checked_image = data.decode(raw,receipt).program
                assert(checked_image == expected,"Changed role image")
                if input.mode == "EarlyMovement" then
                    -- Only a returned handle and running marker prove native start.
                    process_attempt.checkedRole,process_attempt.checkedAttempt = role,attempt
                    process_attempt.checkedImageSha256 = checked_image
                    process_attempt.imageCheckedMs = os.mclock()
                end
            end
            if early_timing then
                early_timing.packageCheckReturnedMs = os.mclock()
                if role == "A" then early_startup.firstClientPackageCheckReturnedMs = early_timing.packageCheckReturnedMs end
            end
            budget()
            local checked_script
            verify_script,checked_script = status.script_guard(role,attempt,queued_script,request.launched)
            if input.mode == "EarlyMovement" then process_attempt.checkedScriptSha256 = checked_script end
            if observed then rejoin.script(observed,role,attempt,queued_script,request.launched) end
            if contact then contact.request(input.contact,role,attempt,queued_script,request.launched) end
            if timing then timing.confirmEntered = os.mclock() end
            if early_timing then early_timing.confirmEnteredMs = os.mclock() end
            assert(timed_hashes("confirm",provider.confirm_start,role,attempt,request) == true,"Role admission unavailable")
            if early_timing then early_timing.confirmReturnedMs = os.mclock() end
            if timing then timing.confirmReturned = os.mclock() end
            if verify_trial then verify_trial() end
            assert(initial_window.native_mode(ctx,input.mode,role,attempt,request,channel) == steady_window_mode,
                   "Initial Steady window changed during role admission")
            assert(request.argv[1] == queued_image and status.script_argument(request.argv) == queued_script,
                   "Queued role arguments changed during admission")
            if verify_script then verify_script() end
            assert(request.envs == envs and envs.WRECKSHOP_PRIVATE_HELPER_SHA256 == expected_helper,
                   "Role helper changed during admission")
            check_paired_env(role,attempt,envs)
            check()
            if early_timing then early_timing.verifyReturnedMs = os.mclock() end
        end
        local verify_start = verify
        if native_hash_timing then
            verify_start = function(...) return timed_hashes("verify",verify,...) end
        end
        local dir = path.join(ctx.work_dir,role)
        if observed and role == "BClean" and not concurrent then
            observer.sample(observed,"ReplacementStarting",started.B)
        end
        if timing then timing.startEntered = os.mclock() end
        if early_timing then early_timing.processStartEnteredMs = os.mclock() end
        local handle = process.start(ctx,{argv=request.argv, cwd=request.cwd, envs=envs, dir=dir,
            replacementTiming=timing, moving_exit_qpc=rejoin and rejoin.requires_exit_clock(input.variant,role,attempt),
            verify=verify_start, deadline=deadline, timeout_ms=math.max(1,math.floor(deadline-os.mclock())),
            allow_failure=true,logs_only=true,stream_status=true,lifecycle=channel,steady_window_mode=steady_window_mode,
            frame_control_requested=input.frame_control_requested == true and input.mode == "EarlyMovement" and role == "A"})
        if early_timing then early_timing.processStartReturnedMs = os.mclock() end
        if timing then timing.startReturned = os.mclock() end
        local child = {role=role, handle=handle, attempt=attempt, verify_script=verify_script}
        active[role],started[role] = child,child
        table.insert(ordered,child)
        handle.attempt.role,handle.attempt.attempt = role,attempt
        local marker = path.join(dir,"running.json")
        while not os.isfile(marker) do
            budget()
            if handle.child_exit() or handle.poll(15) then
                if role == "Incompatible" and os.isfile(marker) then break end
                local terminal = finish(role,true)
                fail(status.active_failure(role,{HasExited=true,ExitCode=terminal.code},{}))
            end
        end
        local raw = io.readfile(marker,{encoding="binary"})
        local running = data.decode(raw,marker)
        local bytes = import("core.base.bytes", {anonymous=true})
        handle.attempt.runningSha256 = hash.sha256(bytes(raw)):upper()
        assert(running.schema == 1 and type(running.pid) == "number" and running.pid > 0,"Missing child identity")
        child.pid,child.capture = running.pid,running.capture
        if collect or extended or handle.attempt.frameControlRequested == true then
            assert(type(running.capture) == "string" and #running.capture == 32 and running.capture:match("^%x+$") and
                   running.capture == handle.attempt.capture and (not channel or type(handle.observe_client) == "function"),
                   "Missing original role capture or client channel")
        end
        if role == "BClean" and concurrent then
            assert(active.B.pid ~= child.pid and active.B.capture ~= child.capture,"Overlapping clients share identity")
        end
        child.may_exit = role == "Incompatible"
        -- Preserve actual acquisition before a cancellation admission refusal.
        if timing then
            timing.pid,timing.runningObserved,timing.runningSha256 = child.pid,os.mclock(),handle.attempt.runningSha256
        end
        if early_timing then
            early_timing.runningObservedMs = os.mclock()
            if role == "Host" then
                early_startup.hostRunningObservedMs = early_timing.runningObservedMs
                record.phase = "confirm-original-host-start"
            end
        end
        assert(provider.started(role,attempt,child.pid,dir) == true,"Unconfirmed role observation")
        if early_timing then
            early_timing.startedReturnedMs = os.mclock()
            if role == "Host" then early_startup.hostStartConfirmedMs = early_timing.startedReturnedMs end
        end
        if timing then timing.startConfirmed = os.mclock() end
        if observed then observer.event(observed,"start",child) end
        check()
        if input.mode == "H11" and role == "A" then
            status.check_h11(provider.plan,hash.sha256,request.launched,provider.scope)
            child.h11 = {Role=role,Attempt=attempt,Script=request.launched.Script,ScriptSha256=request.launched.ScriptSha256}
        end
        check()
        if early_timing then early_timing.controllerReturnedMs = os.mclock() end
        if early_timing and role == "Host" then
            early_startup.hostStartReturnedMs = early_timing.controllerReturnedMs
            -- The provider owns the actual readiness observation before it
            -- requests A. Record the boundary without inventing a barrier.
            record.phase = "await-provider-first-client"
        end
    end
    local function check_paired_peers()
        check()
        local pids,captures = {},{}
        for _,role in ipairs({"Host","A","B"}) do
            local child = active[role]
            local original = child and child.handle.attempt
            assert(child and child == started[role] and child.attempt == 1 and original.role == role and
                   original.attempt == 1 and original.runningSha256 and original.capture == child.capture and
                   child.pid and child.capture and not pids[child.pid] and not captures[child.capture],
                   "Missing distinct original paired process ownership")
            pids[child.pid],captures[child.capture] = true,true
        end
        budget()
    end
    local function paired_boundary(phase,timing,action,...)
        record.phase = phase
        pending_paired_timing = timing
        timing.requestedMs = os.mclock()
        check_paired_peers()
        timing.enteredMs = os.mclock()
        local accepted
        if input.compactRolePublicationSha256 then
            -- Retain only the existing native role-hash aggregates inside this callback.
            -- Peer checks and teardown are outside the scope, including on refusal.
            local totals = {}
            timing.nativeRoleHashTiming = totals
            accepted = process.with_live_role_hash_timing(ctx,totals,action,...)
        else
            accepted = action(...)
        end
        timing.returnedMs = os.mclock()
        assert(accepted == true,"Paired readiness boundary refused")
        check_paired_peers()
        timing.verifiedMs = os.mclock()
        pending_paired_timing = nil
        return true
    end
    local function barrier(role,name)
        local child = assert(active[role],"Missing barrier owner")
        record.phase = "verify-role-barrier"
        check()
        if observed and name == "replacement-attempt" then
            record.rejoinObservations.frameWaitEntered = os.mclock()
        end
        local proof = provider.confirm_barrier(name,role,child.attempt,child.pid,child.capture,deadline)
        assert(type(proof) == "table" and proof.name == name and proof.role == role and
               proof.attempt == child.attempt and proof.pid == child.pid and proof.capture == child.capture and
               type(child.capture) == "string" and type(proof.sha256) == "string" and
               #proof.sha256 == 64 and proof.sha256:match("^[0-9A-F]+$"),"Unbound independent role barrier")
        if contact then contact.barrier(input.contact,proof,ctx.work_dir) end
        if trial and name == "supplemental-host-bound" then
            host_selection = trial.host_acceptance(input,proof.selection,child.pid,child.capture,proof.sha256)
        end
        if observed then
            observer.event(observed,"barrier",child,name,nil,proof.sha256)
            if name == "replacement-attempt" then
                observer.sample(observed,"FrameJoined",child,nil,proof.sha256)
            end
        end
        if concurrent and name == "replacement-attempt" then
            local original = assert(active.B)
            local live = original.handle.observe_client("after-frame",original.pid)
            assert(live,"Original did not remain live through replacement presentation")
            observer.sample(observed,"OriginalLive",original,not live)
            original.may_exit = true
        end
        local attempt = child.handle.attempt
        attempt.barriers = attempt.barriers or {}
        attempt.barriers[name] = proof.sha256
        check()
    end
    local function stop(role,mode)
        local child = assert(active[role],"Missing active attempt")
        check()
        record.phase = "request-stop"
        local attempt = child.handle.attempt
        -- Keep the original stop verdict separate from the last reached boundary.
        local progress = {phase="resolve-stop-mode",requestedMode=mode}
        attempt.stopProgress = progress
        if observed and role == "B" and mode == "Crash" then
            record.rejoinObservations.crashStopEntered = os.mclock()
        end
        local full = input.mode == "Full" and role == "BClean" and mode == "Crash" and
            import("tools.pipeline.domains.launch.full_observations",opts)
        if mode == "CleanIfRunning" then
            assert(child.may_exit,"Unreviewed conditional stop")
            local live = child.handle.observe_client("before-cleanup",child.pid)
            if observed then observed.BeforeCleanupLive = live end
            mode = live and "Clean" or "ObservedExit"
            child.may_exit = false
        end
        progress.mode = mode
        if mode ~= "ObservedExit" then
            progress.phase = "authorize-stop"
            -- Clean issues the graceful stop. Crash only authorizes the
            -- baseline and time window. Only Launch signals its original child.
            assert(provider.request_stop(role,mode,deadline) == true,"Stop was not authorized")
            if mode == "Crash" then
                progress.phase = "signal-crash"
                check()
                assert(child.handle.observe_client("crash",child.pid),"Crash was not requested")
            end
        end
        -- exit.json is published before the supervisor drains its streams.
        -- Observe the first visible exit, then still require full closure.
        progress.phase = "await-terminal"
        if full then full.observe_crash(ctx.work_dir,assert(active.Host),child,data) end
        while true do
            local done = child.handle.poll(50)
            if full and not attempt.crashObservation then
                full.observe_crash(ctx.work_dir,assert(active.Host),child,data)
            end
            if done then break end
            check_peers(role)
        end
        progress.phase = "verify-terminal"
        local terminal = finish(role)
        assert(terminal.pid == child.pid,"Role identity changed")
        if full then
            local mark = assert(attempt.crashObservation,"Missing original B:2 exit")
            assert(attempt.closed and mark.exitSha256 == attempt.exitSha256 and mark.pid == terminal.pid and
                mark.capture == child.capture and mark.code == terminal.code,"B:2 exit changed during closure")
        end
        if observed and role == "B" and mode == "Crash" then
            local exit = child.handle.attempt
            if rejoin.requires_exit_clock(input.variant,role,child.attempt) then
                assert(exit.closed == true and exit.exitSha256 and terminal.code ~= 0 and
                    exit.exitObservedQpc and exit.exitQpcHz,"Missing original B exit QPC observation")
            end
            observer.sample(observed,"OriginalExited",child,exit.closed == true and exit.exitSha256 ~= nil,exit.exitSha256)
        end
        progress.phase = "check-remaining-peers"
        check()
        progress.phase = "verify-stop-evidence"
        local evidence
        if mode == "ObservedExit" then
            assert(terminal.simulated_crash == nil and child.handle.child_exit(),"Missing original exit")
            evidence = {verdict="observed-exit"}
        else
            progress.phase = "read-stop-diagnostics"
            local stdout, stderr, epoch, replaced = provider.diagnostics(role,child.pid)
            progress.phase = "verify-stop-evidence"
            local problem
            problem,evidence = status.stop_failure(role,mode,terminal.code,stdout,stderr,epoch,replaced)
            if problem then fail(problem) end
            if hostless then
                assert(evidence.verdict == "client-pending-disconnect" and terminal.code == 0,
                       "PendingConnection needs a quit before the first baseline")
            end
            if mode == "Crash" then
                assert(type(epoch) == "number" and epoch > 0 and epoch % 1 == 0 and terminal.simulated_crash and
                       terminal.simulated_crash.request == attempt.crash_request,"Missing observed crash baseline")
                evidence.crash = terminal.simulated_crash
            end
        end
        if extended then
            evidence.capture,evidence.code,evidence.terminalSha256 = child.capture,terminal.code,attempt.terminal_sha256:upper()
            evidence.lifetime = terminal.lifetime
            if role == "BClean" and input.mode == "RejoinVariant" then
                local original = started.B.handle.attempt.lifetime
                local replacement = attempt.lifetime
                local control = import("tools.pipeline.domains.launch.client_control",opts)
                assert(control.earlier(original.created,replacement.created) and
                       (concurrent and control.earlier(replacement.created,original.exited) or
                        not concurrent and control.earlier(original.exited,replacement.created)),
                       "Original and replacement lifetimes disagree with the reviewed order")
            end
        end
        attempt.stop = evidence
        progress.phase = "check-peers-before-stop-confirmation"
        check()
        progress.phase = "confirm-stop"
        assert(provider.stopped(role,child.pid,mode,evidence) == true,"Missing independent stop observation")
        if observed then observer.event(observed,"stop",child,nil,mode) end
        child.confirmed = true
        progress.phase = "check-peers-after-stop-confirmation"
        check()
        progress.phase = "complete"
    end
    local ok,cause = pcall(function()
        assert(type(provider.release)=="function" and type(provider.drain_workers)=="function",
               "Missing reviewed cleanup provider")
        budget()
        if trial then
            assert(type(provider.closed_collection) == "function" and type(provider.confirm_barrier) == "function",
                   "Missing selected Host and original Worker observation bindings")
            for role,image in pairs(input.trialImages) do
                assert(provider.images[role] == image,"Selected provider image differs from reviewed stage")
            end
        end
        record.phase = "session-plan"
        input.verify()
        assert(provider.paired_readiness == nil or type(provider.paired_readiness) == "boolean",
               "Invalid paired readiness selection")
        if paired then
            assert(input.mode == "EarlyMovement" and ctx.command == "live-session" and ctx.host == "windows" and
                   ctx.target == "windows" and ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64" and
                   not ctx.offline and not ctx.slot and not ctx.data_root and collect and
                   type(provider.paired_ready) == "function" and type(provider.connect_ready) == "function",
                   "Missing supervised Windows EarlyMovement readiness binding")
            paired_timing = {ready={},release={A={},B={}}}
            early_startup.pairedReadiness = paired_timing
        end
        local perform,complete = role_order.bind(input,paired)
        if extended then
            assert(type(provider.confirm_barrier) == "function","Missing original lifecycle barrier provider")
        end
        local ops = {check=check,deadline=deadline}
        if input.mode == "Full" then
            local controls = import("tools.pipeline.domains.launch.control_receipts",opts)
            record.controlTiming = data.array()
            function ops.observe_control(step,name,tick,cutoff)
                return controls.observe(record,step,name,tick,cutoff)
            end
        end
        function ops.start(role,attempt)
            if early_startup and role == "A" and not early_startup.firstClientRequestedMs then
                early_startup.firstClientRequestedMs = os.mclock()
                record.phase = "first-client-request"
            end
            return perform("start",role,attempt,start)
        end
        if paired then
            function ops.paired_ready()
                return perform("paired-ready",nil,nil,function()
                    return paired_boundary("paired-ready",paired_timing.ready,provider.paired_ready)
                end)
            end
            function ops.connect_ready(role)
                return perform("connect-ready",role,nil,function()
                    return paired_boundary("connect-ready-" .. role,paired_timing.release[role],provider.connect_ready,role)
                end)
            end
        end
        function ops.stop(role,mode) return perform("stop",role,mode,stop) end
        function ops.barrier(role,name) return perform("barrier",role,name,barrier) end
        assert(provider.execute(ops) == true,"Session plan incomplete")
        check()
        record.phase = "verify-materialized-client-inputs"
        for _,child in ipairs(ordered) do
            if child.verify_script then child.verify_script() end
        end
        record.phase = "verify-session-completion"
        if hostless then
            assert(complete() and started.A and not started.Host and maps.empty(active) and provider.complete() == true and
                   provider.credentials_removed() == true, "Session roles incomplete")
        else
            assert(complete() and started.Host and maps.empty(active) and provider.complete() == true, "Session roles incomplete")
        end
        if collect then
            record.phase = "verify-original-closed-collection"
            assert(type(provider.closed_collection) == "function","Missing original provider collection handoff")
            for _,child in ipairs(ordered) do
                local attempt = child.handle.attempt
                assert(attempt.closed == true and attempt.pid == child.pid and attempt.capture == child.capture and
                    attempt.runningSha256 and attempt.terminal_sha256 and attempt.streams and
                    attempt.exitSha256 and attempt.startedAt and attempt.exitedAt,
                    "Missing original supervised closure for " .. child.role)
            end
            collection = provider.closed_collection()
            assert(data.is_object(collection),"Missing original provider closed source facts")
        end
        if input.mode == "H11" then
            assert(started.A and started.A.h11, "Missing original H11 client launch")
            status.check_h11(provider.plan,hash.sha256,started.A.h11,provider.scope)
        end
        if input.mode == "Protocol" then
            assert(started.Incompatible and started.Incompatible.handle.attempt.stop,
                   "Missing distinct protocol refusal evidence")
        end
        input.verify()
        budget()
    end)
    if not ok then
        if pending_paired_timing then
            pending_paired_timing.failureObservedMs = os.mclock()
        end
        local timings = record.controlTiming
        local pending = timings and timings[#timings]
        if pending and pending.phase == "call-entered" then
            -- An exception was observed. The call has no return tick or time.
            pending.failureObservedMs = os.mclock()
            pending.phase = "call-failure-observed"
        end
        local primary = record.primaryFailure
        if type(primary) ~= "table" or type(primary.phase) ~= "string" or primary.phase == ""
                or type(primary.reason) ~= "string" or primary.reason == "" then
            primary = nil
        end
        local earlier = primary and primary.reason or first or ctx.launch_failure
        record.failureCode = record.failureCode or reason.code(earlier or cause)
        first = earlier or ("Session failed during " .. record.phase)
        if not primary then record.primaryFailure = {phase=record.phase,reason=first} end
        if early_startup and not early_startup.firstClientRequestedMs then
            early_startup.failureObservedMs = os.mclock()
        end
    end
    local cleanup_started = os.mclock()
    -- Signal all owned trees before waiting for any one of them.
    local children = {}
    for _, item in ipairs(ordered) do
        local child = active[item.role]
        if child then child.signalled = pcall(child.handle.cancel) end
    end
    for _, item in ipairs(ordered) do
        local child = active[item.role]
        if child then
            table.insert(children,{role=child.role,steps={
                {reason="Role cancellation failed for " .. child.role,action=function() return child.signalled end},
                {reason="Role cleanup unresolved for " .. child.role,action=function()
                    local closed, row = pcall(child.handle.finish,true)
                    return closed and (not child.pid or row.pid == child.pid) and row.cleanup_failed == false
                        and not child.handle.attempt.cleanup_failed
                end}
            }})
        elseif item.close_unresolved then
            table.insert(children,{role=item.role,steps={{
                reason="Role cleanup unresolved for " .. item.role,action=function() return false end
            }}})
        end
    end
    local final = status.teardown(first,children,{{reason="Worker cleanup incomplete",
        action=function() return provider.drain_workers() == true end}}, function()
        return status.release_session(ctx,provider.release)
    end)
    record.teardownMs = os.mclock() - cleanup_started
    record.released,record.cleaned = final.released,data.array(final.cleaned)
    if final.failure then ctx.launch_failure = final.failure; raise("%s",final.failure) end
    return true, collection, host_selection
end
