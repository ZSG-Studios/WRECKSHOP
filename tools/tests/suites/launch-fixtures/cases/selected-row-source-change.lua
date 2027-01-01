-- A changed selected-row helper must refuse a review that already loaded it.
-- The trial reader is real. Only the input decoding and projection are stubbed.
local function refusal(ctx, case_dir, name)
    local root = path.join(case_dir, name)
    local gameplay = path.join(root, "tools/pipeline/domains/gameplay")
    local trial = path.join(gameplay, "trial")
    local function write(file, source)
        os.mkdir(path.directory(file))
        io.writefile(file, source)
    end
    write(path.join(root, "tools/pipeline/core/data.lua"), "function unused() end\n")
    write(path.join(root, "tools/pipeline/backends", ctx.host, "gameplay.lua"), "function unused() end\n")
    os.mkdir(trial)
    os.cp(path.join(ctx.root, "tools/pipeline/domains/gameplay/trial/live.lua"), path.join(trial, "live.lua"))
    for _, module in ipairs({"common", "disk", "finish", "ledger", "workers", "projection", "pair"}) do
        write(path.join(trial, module .. ".lua"), "function unused() end\n")
    end
    write(path.join(trial, "selected_row.lua"), "function read() return 'original' end\n")
    write(path.join(trial, "binding.lua"), [=[
local selected = import("selected_row", {rootdir=os.scriptdir(), anonymous=true})
function read() return selected.read() end
]=])
    write(path.join(trial, "evidence.lua"), [=[
function init() end
function pin() end
function document(_, input)
    return {Phase="draft", change=path.filename(input.Path)=="changed.json"}
end
]=])
    write(path.join(trial, "closed.lua"), [=[
local directory = os.scriptdir()
function project(p, request)
    assert(p.binding.read()=="original", "expected the original helper to have loaded")
    if request.change then
        io.writefile(path.join(directory, "selected_row.lua"), "function read() return 'changed' end\n")
    end
    return {}
end
]=])
    local reader = import("trial.live", {rootdir=gameplay, anonymous=true})
    local error_text
    try {
        function()
            reader.run({root=root, host=ctx.host, command="live-gameplay-review", offline=true,
                args={"draft", "--review-input=" .. name .. ".json", "--review-input-sha256=fixture"},
                cancelled=function() return true end})
        end,
        catch {function(err) error_text=tostring(err) end}
    }
    assert(not os.exists(path.join(root, "paired-draft")), "Refusal published a trial review")
    return error_text
end

function check(ctx, row, _, case_dir)
    assert(row.id=="selected-row-source-change", "Wrong selected row source case")
    local unchanged = refusal(ctx, case_dir, "unchanged")
    assert(unchanged and unchanged:find("closed gameplay review cancelled", 1, true),
        "Unchanged helper did not reach the cancellation boundary")
    local changed = refusal(ctx, case_dir, "changed")
    assert(changed and changed:find("trial reader changed during review", 1, true)
        and changed:find("selected_row.lua", 1, true), "Changed selected-row helper was not refused")
    return {result="pass", unchangedReachedCancellation=true, changedHelperRefused=true}
end
