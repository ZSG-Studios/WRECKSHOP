-- Public diagnostics are selected from the launcher's own fixed vocabulary.
-- Never publish command arguments, environment values or private provider errors.
local pcall = import("lib.lua.pcall", {anonymous=true})
local roles = {Host=true, Blank=true, A=true, B=true, BClean=true, BCrash=true, Incompatible=true}
local reasons = {}
for _, value in ipairs({
    "log capture failed", "has no active attempt", "exited before the requested Clean",
    "exited before the requested Crash", "quit marker appeared before the stop request",
    "needs an independently observed baseline before clean leave", "stop deadline elapsed before pixel evidence",
    "did not stop within its deadline", "stop logs did not drain", "did not produce a distinct crash exit",
    "did not finish its ordinary stop", "local exit diagnostic missing or ambiguous",
    "leave request does not match the observed epoch", "disconnect did not follow the matching leave request"
}) do reasons[value] = true end

local function integer(n)
    return type(n) == "number" and n % 1 == 0 and n >= -2147483648 and n <= 2147483647
end

function native_failure(outer, inner, expected_refusal)
    if not integer(inner) then return "native status unavailable" end
    local disagreement = (not integer(outer) or outer ~= (inner == 0 and 0 or 1)) and "supervisor status differs" or nil
    if inner ~= 0 and not expected_refusal then return "exit " .. tostring(inner), disagreement end
    return disagreement
end

function role_failure(message)
    local role, detail = message:match("^(%a+) (.+)$")
    if not roles[role] then return nil end
    if reasons[detail] then return message end
    local code = detail:match("^exited early with code (%-?%d+)$")
    if code and #(code:gsub("^%-","")) <= 10 and integer(tonumber(code)) then return message end
end

-- Only report an owned process exit or a failed pump. Never project the pump's error text.
function active_failure(role, process, pumps)
    assert(roles[role] and type(process.HasExited) == "boolean", "unknown active process state")
    if process.HasExited then
        if not integer(process.ExitCode) then return "native status unavailable" end
        return role .. " exited early with code " .. string.format("%d", process.ExitCode)
    end
    for _, pump in ipairs(pumps) do
        if pump.IsFaulted == true or pump.IsCanceled == true or pump.IsCompleted == true then return role .. " log capture failed" end
        assert(pump.IsFaulted == false and pump.IsCanceled == false, "unknown log capture state")
    end
end

-- Inputs are the ordered stop diagnostics from the drained stdout and stderr streams.
-- Preserve the first return value as a failure or nil. Only a successful stop yields evidence.
local function diagnostic_lines(values)
    if type(values) ~= "table" or values.pairs ~= nil then return false end
    local count = 0
    for key,value in pairs(values) do
        if not integer(key) or key < 1 or key > #values or type(value) ~= "string" then return false end
        count = count+1
    end
    return count == #values
end

-- replaced is the variant and epoch of the Host's replacement record, given only
-- when the provider held that record before it asked for the stop.
function stop_failure(role, mode, code, output, errors, epoch, replaced)
    assert(roles[role] and (mode == "Clean" or mode == "Crash"), "unknown role or stop mode")
    if not integer(code) then return "native status unavailable" end
    assert(diagnostic_lines(output) and diagnostic_lines(errors), "missing stop diagnostics")
    if mode == "Crash" then
        if code == 0 or #output > 0 or #errors > 0 then return role .. " did not produce a distinct crash exit" end
        return nil, {verdict = "crash-exit", epoch = epoch}
    end
    if code ~= 0 or #errors > 0 then return role .. " did not finish its ordinary stop" end
    if role == "Host" then
        if #output ~= 2 or output[1] ~= "host_stop phase=requested" or output[2] ~= "host_stop phase=complete" then
            return "Host requested/complete diagnostics missing or out of order"
        end
        return nil, {verdict = "host-complete"}
    end
    if role == "Blank" or role == "Incompatible" then
        if #output ~= 1 or output[1] ~= "client_leave phase=local_exit scope=no_session epoch=none" then
            return role .. " local exit diagnostic missing or ambiguous"
        end
        return nil, {verdict = role == "Blank" and "blank-local-exit" or "protocol-local-exit"}
    end
    local request_error = role .. " leave request does not match the observed epoch"
    -- WS-216: the Host closed this client when it admitted the same player again,
    -- so its later quit finds no session.
    if replaced and replaced.variant == "concurrent-same-player" and role == "B" and
       type(epoch) == "number" and epoch > 0 and epoch % 1 == 0 and replaced.epoch == epoch and
       #output == 1 and output[1] == "client_leave phase=local_exit scope=no_session epoch=none" then
        return nil, {verdict = "client-replaced-local-exit", epoch = epoch, hostRetirement = "replacement"}
    end
    -- A quit before the first baseline has no epoch to bind. Once a baseline is
    -- observed, only the epoch-bound lines below are accepted.
    if epoch == nil and #output == 2 and
       output[1] == "client_leave phase=requested scope=pending_connection epoch=none tick=none" then
        if output[2] ~= "client_leave phase=disconnected scope=pending_connection epoch=none" then
            return role .. " disconnect did not follow the matching leave request"
        end
        return nil, {verdict = "client-pending-disconnect", hostRetirement = "pending independent observation"}
    end
    if type(epoch) ~= "number" or epoch <= 0 or epoch % 1 ~= 0 or #output ~= 2 or type(output[1]) ~= "string" then
        return request_error
    end
    local identity = string.format("%d", epoch)
    local digits = output[1]:match("^client_leave phase=requested scope=local epoch=" .. identity .. " tick=(%d+)$")
    if not digits then return request_error end
    local tick = tonumber(digits)
    local normalized = digits:gsub("^0+", "")
    if normalized == "" then normalized = "0" end
    if not tick or #normalized > 19 or (#normalized == 19 and normalized > "9223372036854775807") or
       string.format("%d", tick) ~= normalized then return request_error end
    if output[2] ~= "client_leave phase=disconnected scope=local epoch=" .. identity then
        return role .. " disconnect did not follow the matching leave request"
    end
    return nil, {verdict = "client-local-disconnect", epoch = epoch, requestedTick = tick,
                 hostRetirement = "pending independent observation"}
end

function start_deadline(attempt, elapsed, limit)
    if type(elapsed) ~= "number" or type(limit) ~= "number" or elapsed < 0 or not (elapsed < limit) then
        attempt.substep, attempt.reason = "verify-session-deadline", "session-deadline-expired"
        raise("Session deadline expired")
    end
end

-- Sample the session clock after preparation, at the point where the caller can start.
function start_checked(attempt, elapsed_now, limit, start)
    start_deadline(attempt, elapsed_now(), limit)
    attempt.substep = "start-native-process"
    return start()
end

function start_category(step, kind, code)
    if step == "approved-issue-hook" then return {kind="opaque-hook-threw"} end
    if kind == "native-os-error" and integer(code) then return {kind=kind, osErrorCode=code} end
    if kind == "access-denied" or kind == "filesystem-io-error" or kind == "image-unavailable" or kind == "stream-setup" then
        return {kind=kind}
    end
    return {kind="local-start-failure"}
end

-- Snapshot only the public script argument. Never retain role argv or tickets.
function script_argument(argv)
    local file
    for index,arg in ipairs(argv) do
        if arg == "--script" then
            assert(not file and type(argv[index+1]) == "string","Ambiguous client script")
            file = argv[index+1]
        end
    end
    return file
end

function script_guard(role,attempt,file,launched)
    if not file then
        assert(not launched or (not launched.Script and not launched.ScriptSha256),"Missing client script argument")
        return
    end
    assert(launched and launched.Role == role and launched.Attempt == attempt and
           launched.Script == file and path.is_absolute(file),"Wrong original client script")
    local digest = launched.ScriptSha256
    local function verify()
        assert(os.isfile(file) and not os.islink(file),"Original client script changed")
        local checked = hash.sha256(file):upper()
        assert(checked == digest,"Original client script changed")
        return checked
    end
    return verify,verify()
end

-- Copy the original A input into the public plan before it is serialized. The
-- original launcher arguments remain a separate observation for terminal readback.
function h11_start(stock_steps)
    local original
    for _, step in ipairs(stock_steps) do
        if step.Action == "Start" and step.Role == "A" and step.Attempt == 1 then
            assert(not original, "H11 original A identity differs")
            original = step
        end
    end
    assert(original and type(original.Script) == "string" and #original.Script > 0 and
           type(original.ScriptSha256) == "string" and #original.ScriptSha256 == 64 and
           original.ScriptSha256:match("^%x+$"), "H11 original client input unavailable")
    return {Action = "Start", Role = original.Role, Attempt = original.Attempt,
            Script = original.Script, ScriptSha256 = original.ScriptSha256}
end

function check_h11(plan, digest, launched, scope)
    assert(scope == "windows-live-h11" and plan.Mode == "H11", "wrong H11 collection scope")
    local selected
    for _, step in ipairs(plan.Steps) do
        if step.Action == "Start" and step.Role == "A" then
            assert(not selected and step.Attempt == 1, "H11 original A identity differs")
            selected = step
        end
    end
    assert(selected and type(launched) == "table" and launched.Role == selected.Role and
        launched.Attempt == selected.Attempt and type(selected.Script) == "string" and #selected.Script > 0 and
        selected.Script == launched.Script and selected.ScriptSha256 == launched.ScriptSha256 and
        type(selected.ScriptSha256) == "string" and #selected.ScriptSha256 == 64 and
        selected.ScriptSha256:match("^%x+$") and selected.ScriptSha256 == plan.ScriptSha256 and
        digest(selected.Script):upper() == selected.ScriptSha256:upper(),
        "H11 original client input changed")
    return selected
end

-- An independent reviewer writes this designation. Capture embeds it and the
-- provider checks it again, so both hold it to the same terms and input pins.
function h11_selection(selected, pins, data)
    local refusal = "independently reviewed original H11 designation required"
    local function pin(value)
        return type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$") ~= nil
    end
    assert(data.is_object(selected) and selected.SchemaVersion == 1 and selected.Kind == "SupervisedH11" and
           selected.ScriptParticipant == "A:1" and selected.OpenSeconds == 30 and selected.AlignedTick == 1800 and
           type(selected.SetupReviewRef) == "string" and selected.SetupReviewRef:match("%S") and
           #selected.SetupReviewRef <= 256, refusal)
    local fields = {SchemaVersion=true, Kind=true, ScriptParticipant=true, OpenSeconds=true, AlignedTick=true,
                    SetupReviewRef=true, ScenarioSha256=true, SourceSha256=true, HookSha256=true}
    for key in pairs(selected) do assert(fields[key], refusal) end
    for _, name in ipairs({"ScenarioSha256", "SourceSha256", "HookSha256"}) do
        assert(pin(selected[name]) and selected[name] == pins[name],
               "original H11 reviewed input correspondence differs")
    end
    return selected
end

local function append(first, later)
    if first and later then return first .. "; " .. later end
    return first or later
end

-- Each step has its own protected call. Later owned cleanup is mandatory even
-- after a failed wait, failed stop or failed disposal.
function cleanup(first, steps)
    local failed = false
    for _, step in ipairs(steps) do
        local ok, result = pcall(step.action)
        if not ok or result == false then
            failed = true
            first = append(first, step.reason)
        end
    end
    return first, not failed
end

-- Keep the primary outcome separate from cleanup. Only these stable public
-- dispositions cross the provider boundary, never raw exceptions or paths.
local cleanup_kinds = {
    ["original worker closure remains unconfirmed"]="worker-closure",
    ["original Full data cleanup unresolved"]="full-data",
    ["original observation handle closure unresolved"]="observer",
    ["original private connection cleanup unresolved"]="connection"
}

function cleanup_observation(preparation,release)
    local report = {}
    if type(preparation) == "table" and preparation.primary == "failed" then
        report.preparation = "failed"
        report.preparationCleanup = preparation.cleanup_complete == true and "complete" or "unconfirmed"
        if type(release) ~= "table" then report.release = "unavailable" end
    end
    if type(release) == "table" then
        report.release = release.complete == true and "complete" or "unconfirmed"
        local failures = {}
        if type(release.failures) == "table" then
            for _,name in ipairs(release.failures) do
                failures[cleanup_kinds[name] or "unclassified"] = true
            end
        end
        if not table.empty(failures) then
            report.release,report.unresolved = "unconfirmed",failures
        end
    end
    if not table.empty(report) then return report end
end

function release_session(ctx,release)
    -- The provider publishes its optional report during release.
    local ok, accepted = pcall(release)
    local report = cleanup_observation(nil,ctx.daybreak_release_result)
    if report and report.release ~= "complete" then return nil, true end
    if not ok then raise("Provider session release raised without an incomplete report") end
    if accepted ~= true then return nil, true end
end

function teardown(first, children, workers, release)
    local observed, children_closed = {}, true
    for index=#children,1,-1 do
        local child = children[index]
        local complete
        first, complete = cleanup(first, child.steps)
        if complete then table.insert(observed, child.role) else children_closed = false end
    end
    local workers_closed
    first, workers_closed = cleanup(first, workers)
    local ok, fault, provider_unconfirmed = pcall(release)
    if not ok then first = append(first,"Process or image finalization did not complete")
    elseif fault then first = append(first,"Reviewed image lease disposal failed for " .. fault)
    elseif provider_unconfirmed then first = append(first,"Provider session release remains unconfirmed") end
    return {failure=first, cleaned=observed, released=children_closed and workers_closed and ok and not fault and not provider_unconfirmed}
end

function publish(first, manifest, write_manifest, write_receipt)
    local receipt = {launcher="launcher.json"}
    local ok, digest = pcall(write_manifest,manifest)
    if ok and type(digest) == "string" and #digest == 64 and digest:match("^%x+$") then
        receipt.launcherSha256 = digest
    else
        first = append(first,"Launcher manifest publication failed")
    end
    receipt.exitCode, receipt.result, receipt.error = first and 1 or 0, first and "fail" or "pass", first
    local written, accepted = pcall(write_receipt,receipt)
    if not written or accepted == false then
        first = append(first,"Session receipt publication failed")
    elseif not first and (receipt.result ~= "pass" or receipt.exitCode ~= 0) then
        first = "Session receipt rejected the result"
    end
    return first, receipt
end
