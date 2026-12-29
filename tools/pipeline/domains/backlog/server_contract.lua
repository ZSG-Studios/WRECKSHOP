-- Read-only registrations for declarations still owned by the active product
-- writer or Daybreak. Their inline bodies must stay in the original modules.
-- Reconcile the legacy group routes and individual suite routes identically.
local count = 123
local split = 40
local inline = 83
local split_sha256 = "7D4B79C43EF34BD2AF726AA95EFDD71FABACE3EE19C373E361C244DA25C6E0C7"
local inline_sha256 = "2891EEE17A57A2C6BF64812272211E5EDD0D2F2BFAE2F95CC967ADC84AF6CB07"

local function groups(ctx)
    local api = import("server_selection",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
    local filters = {}
    for group,names in pairs(api.inventory(ctx.root)) do
        for _,filter in ipairs(names) do
            assert(not filters[filter],"Repeated server selector " .. filter)
            filters[filter] = group
        end
    end
    return filters
end

function index(ctx,tools)
    local dir = path.join(ctx.root,"tools/tests/suites/native-rust-server")
    local suite = tools.read_json(path.join(dir,"suite.json"))
    assert(suite.schema == 1 and suite.name == "native-rust-server" and suite.coordinator == "run.lua" and
           #suite.cases == count and split + inline == count,"Incomplete server registration")
    local required,ids,first,rest = groups(ctx),{},{},{}
    for i,entry in ipairs(suite.cases) do
        local label = suite.name .. "/" .. entry.id .. " [" .. entry.file .. "]"
        assert(not ctx.cancelled() and not ids[entry.id] and
               entry.file == "cases/" .. entry.id .. ".json",label)
        local row = tools.read_json(path.join(dir,entry.file))
        assert(row.id == entry.id and type(row.source) == "string" and required[row.filter] and
               row.id == row.filter:match("([%w_]+)$"):gsub("_","-"),label .. " invalid selector")
        local original = i <= split
        for key in pairs(row) do
            assert(key=="id" or key=="source" or key=="filter" or not original and
                   (key=="group" or key=="source_hold" or key=="windows_only"),label .. " unexpected field")
        end
        local pin = row.id .. "=" .. row.filter .. "=" .. row.source
        if original then
            table.insert(first,pin)
        else
            assert(row.group == required[row.filter] and type(row.windows_only) == "boolean" and
                   (row.source_hold == "daybreak" or row.source_hold == "reserved-writer"),label .. " source binding")
            table.insert(rest,table.concat({pin,row.group,row.source_hold,tostring(row.windows_only)},"="))
        end
        row.file,ids[row.id],required[row.filter] = entry.file,row,nil
    end
    assert(table.empty(required) and #first == split and #rest == inline and
           tools.digest(table.concat(first,"\n")) == split_sha256 and
           tools.digest(table.concat(rest,"\n")) == inline_sha256,
           "Server group, declaration, platform or original selector pin differs")
    return ids,suite.cases
end

function selected(ctx,tools,rows)
    -- Build's test-server adapter enters run_batch directly, bypassing run().
    local registered,ordered = index(ctx,tools)
    if ctx.scope == "suite" then assert(#rows == count,"Missing native server case") end
    for i,row in ipairs(rows) do
        local declared = registered[row.id]
        assert(declared and (ctx.scope ~= "suite" or ordered[i].id == row.id) and
               row.file == declared.file and row.source == declared.source and
               row.filter == declared.filter and row.source_hold == declared.source_hold and
               row.group == declared.group and row.windows_only == declared.windows_only,
               "Unregistered or displaced server selector " .. tostring(row.id))
        registered[row.id] = nil
    end
end
