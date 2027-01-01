-- Retain the original and supplemental selector sets across source moves.
-- The 156 additional entries also pin the group, physical status and OS gate.
local count = 196
local initial = 40
local additional = 156
local initial_sha256 = "0F09ABD39410F83CC1D54886326A673B39DD7C159E57EECFE9C884FF191E0048"
local additional_sha256 = "9FCD13F396BF2388D13633577140CAAB277723759684670D9C81E9F43972A9F8"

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
           #suite.cases == count and initial + additional == count,"Incomplete server registration")
    local sources = import("rust_source",{rootdir=os.scriptdir(),anonymous=true})
    local required,ids,first,rest,physical = groups(ctx),{},{},{},{}
    for i,entry in ipairs(suite.cases) do
        local label = suite.name .. "/" .. entry.id .. " [" .. entry.file .. "]"
        assert(not ctx.cancelled() and not ids[entry.id] and
               entry.file == "cases/" .. entry.id .. ".json",label)
        local row = tools.read_json(path.join(dir,entry.file))
        assert(row.id == entry.id and type(row.source) == "string" and required[row.filter] and
               row.id == row.filter:match("([%w_]+)$"):gsub("_","-") and not physical[row.source] and
               entry.native_source == sources.parent(row.source),label .. " invalid selector")
        physical[row.source] = true
        local original = i <= initial
        for key in pairs(row) do
            assert(key=="id" or key=="source" or key=="filter" or not original and
                   (key=="group" or key=="windows_only"),label .. " unexpected field")
        end
        local pin = row.id .. "=" .. row.filter .. "=" .. row.source
        if original then
            table.insert(first,pin)
        else
            assert(row.group == required[row.filter] and type(row.windows_only) == "boolean",label .. " source binding")
            table.insert(rest,table.concat({pin,row.group,"split",tostring(row.windows_only)},"="))
        end
        row.file,ids[row.id],required[row.filter] = entry.file,row,nil
    end
    assert(table.empty(required) and #first == initial and #rest == additional and
           tools.digest(table.concat(first,"\n")) == initial_sha256 and
           tools.digest(table.concat(rest,"\n")) == additional_sha256,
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
               row.filter == declared.filter and row.source_hold == nil and
               row.group == declared.group and row.windows_only == declared.windows_only,
               "Unregistered or displaced server selector " .. tostring(row.id))
        registered[row.id] = nil
    end
end
