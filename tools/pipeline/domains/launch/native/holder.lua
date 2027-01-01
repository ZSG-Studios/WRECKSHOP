-- Pipe client for `wreckshop-launch hold`. It only moves lines. Which inputs
-- are held, and what an answer permits, belongs to the caller.
local pcall = import("lib.lua.pcall", {anonymous=true})
local pipe = import("core.base.pipe", {anonymous=true})
local process = import("core.base.process", {anonymous=true})
local bytes = import("core.base.bytes", {anonymous=true})
local scheduler = import("core.base.scheduler", {anonymous=true})

-- A forgotten holder releases every input by itself. A live session that needs
-- longer is refused at its next check, never silently unheld.
local LIFE_MS = 300000

function open(ctx,image)
    local input,writer = pipe.openpair("BA",65536)
    local reader,output = pipe.openpair("AB",8192)
    assert(input and writer and reader and output,"role input holder pipes unavailable")
    local child = assert(process.openv(image,{"hold",tostring(os.getpid()),tostring(LIFE_MS)},
        {curdir=ctx.root,stdin=input,stdout=output,stderr=output}),"role input holder unavailable")
    input:close()
    local buffer,pending,sequence,inputs,ended,closed = bytes(4096),"",0,0,false,false
    local function wait(ms)
        -- An exit is observed once. Waiting on that process again fails.
        if ended then return true end
        local state = coroutine.wrap(function() return child:wait(ms) end)()
        if state == 1 then ended = true end
        return ended
    end
    local holder,sent_inputs = {},{}
    local function refusal(text)
        local index = tonumber(text:match("refused (%d+)"))
        return index and "refused input " .. index .. ": " .. tostring(sent_inputs[index])
    end
    -- Why the first failed check failed, for local diagnosis only. It decides
    -- nothing. A holder that refused an input has already exited, so its last
    -- line is read here.
    local function lost(why)
        if not holder.reason then
            local readable,read = pcall(function() return reader:read(buffer,4096,{block=false}) end)
            if readable and read > 0 then pending = pending .. buffer:str(1,read) end
            holder.reason = refusal(pending) or
                why .. (pending ~= "" and " [" .. pending:sub(1,200) .. "]" or "")
        end
        return false
    end
    function holder.hold(kind,file)
        assert(not closed and not ended,"role input holder lost")
        assert((kind == "file" or kind == "tree" or kind == "absent") and not file:find("[\r\n]"),
               "unholdable role input")
        local line = bytes(kind .. " " .. path.absolute(file,ctx.root) .. "\n")
        table.insert(sent_inputs,kind .. " " .. file)
        local sent,count = pcall(function() return writer:write(line,{block=true,timeout=2000}) end)
        if not sent or count ~= line:size() then
            lost("input write failed: " .. tostring(count))
            assert(false,"role input holder lost")
        end
        inputs = inputs+1
    end
    -- True only for this request's own answer from the same live process.
    function holder.check()
        if closed then return false end
        if not scheduler.co_running() then return lost("check outside a scheduler task") end
        if wait(0) then return lost("holder exited before the request") end
        sequence = sequence+1
        local request = bytes("check " .. sequence .. "\n")
        -- A holder that exited can break the pipe before its exit is observed.
        local sent,count = pcall(function() return writer:write(request,{block=true,timeout=2000}) end)
        if not sent or count ~= request:size() then
            return lost("check write failed: " .. tostring(count))
        end
        local deadline = os.mclock()+5000
        while true do
            local readable,read = pcall(function() return reader:read(buffer,4096,{block=false}) end)
            if not readable or read < 0 then return lost("answer read failed: " .. tostring(read)) end
            if read > 0 then
                pending = pending .. buffer:str(1,read)
                local line,rest = pending:match("^([^\n]*)\n(.*)$")
                if line then
                    pending = rest
                    -- Every input sent must be among those held.
                    local answer = line:gsub("\r$","")
                    if answer == "same " .. sequence .. " " .. inputs then return true end
                    holder.reason = holder.reason or refusal(answer) or
                        "answered " .. answer .. " after " .. inputs .. " inputs"
                    return false
                end
            else
                local left = deadline-os.mclock()
                if left <= 0 then return lost("no answer within 5000 ms") end
                if wait(0) then return lost("holder exited without an answer") end
                -- The pending read is collected only by the task's own pipe wait
                -- or when the task yields, and a sleep costs a timer tick. A
                -- plain coroutine collects neither and is refused at the top.
                -- This process keeps the write end, so a dead holder raises no
                -- end of file: the wait is short and wait(0) above finds it.
                local waited,events = pcall(function() return reader:wait(pipe.EV_READ,math.min(left,100)) end)
                if not waited or events < 0 then return lost("answer wait failed: " .. tostring(events)) end
            end
        end
    end
    -- Ends the process at once. Later checks refuse.
    function holder.kill()
        if not closed then child:kill() end
    end
    -- Returns only after the process ended, so its handles are released.
    function holder.close()
        if closed then return true end
        closed = true
        pcall(function() writer:close() end)
        local done = wait(2000)
        if not done then
            child:kill()
            done = wait(2000)
        end
        pcall(function() reader:close() end)
        pcall(function() output:close() end)
        assert(done,"role input holder exit unconfirmed")
        coroutine.wrap(function() child:close() end)()
        return true
    end
    return holder
end
