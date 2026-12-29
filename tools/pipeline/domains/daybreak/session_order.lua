-- Public scenario projection only. Providers retain observations, deadlines and evidence.
-- ops from live_roles are already guarded by Launch role_order; no second state machine.
local function clone(row)
    local out={}; for key,value in pairs(row) do out[key]=value end; return out
end
local roles={BOriginal="B",BReplacement="BClean"}
local function role(name) return roles[name] or name end
local function append(out,kind,name,value,source,derived)
    out[#out+1]={kind=kind,role=name,value=value,source=source,derived=derived or false}
end

-- plan is the reviewed selected protocol plan (including ProbeProtocol), or one
-- selected rejoin recipe. Never loads or materializes scripts.
function project(input,plan)
    assert(type(input)=="table" and type(plan)=="table","Reviewed selection and plan required")
    assert(input.mode=="Protocol" or input.mode=="RejoinVariant","Unsupported session projection")
    if input.mode=="RejoinVariant" then
        assert(input.variant=="crash-rejoin-inside-timeout" or input.variant=="crash-rejoin-moving-owner" or input.variant=="concurrent-same-player",
               "Unreviewed rejoin variant")
    end
    local rows=plan.Steps or plan.steps
    assert(type(rows)=="table" and #rows>0,"Reviewed ordered steps required")
    local out={}; local probe=false
    for _,original in ipairs(rows) do
        local row=clone(original)
        local name=role(row.Role)
        if row.Action=="ProbeProtocol" then
            assert(input.mode=="Protocol" and not probe and row.Role=="Incompatible" and row.Attempt==1,
                   "Unexpected protocol probe")
            probe=true
            append(out,"start","Incompatible",1,row)
            append(out,"barrier","Incompatible","protocol-refusal",row)
            append(out,"stop","Incompatible","CleanIfRunning",row)
            append(out,"barrier","Host","protocol-host-after",row)
            append(out,"barrier","A","protocol-a-after",row)
        elseif row.Action=="Start" then
            local attempt=row.Attempt or 1
            if input.mode=="Protocol" and name=="B" then
                assert(probe and attempt==2,"Selected protocol B:2 must follow original probe")
            end
            append(out,"start",name,attempt,row)
        elseif row.Action=="Stop" then
            append(out,"stop",name,row.Mode or "Clean",row)
        elseif row.Action=="Wait" then
            if input.mode=="RejoinVariant" then
                if row.Signal=="original-holds-after-entry" then
                    append(out,"barrier","B","variant-original-first-baseline",row,true)
                elseif row.Signal=="replacement-retired-old-peer-before-timeout" or
                       row.Signal=="overlap-retired-old-generation" then
                    append(out,"barrier","BClean","replacement-attempt",row,true)
                end
                append(out,"barrier",name,row.Signal,row)
                if row.Signal=="single-generation-effect" then
                    append(out,"barrier","BClean","variant-replacement-final-recipient",row,true)
                end
            elseif row.Signal=="host-ready" or row.Signal=="a-exit" or row.Signal=="b-first-join" then
                append(out,"barrier",name,row.Signal,row)
            else
                append(out,"observe",name,row.Signal,row)
            end
        else
            raise("Unsupported public scenario action")
        end
    end
    assert(input.mode~="Protocol" or probe,"Selected protocol probe missing")
    return out
end

-- Optional standalone binding to the same Launch order used by live_roles.
-- action(kind,role,value,channel,row) owns all real operations and qualifications.
-- live_roles integrations should instead pass its already-bound ops to execute.
function bind(ctx,input,action)
    assert(type(action)=="function","Public boundary callback required")
    local order=import("tools.pipeline.domains.launch.role_order",{rootdir=ctx.root,anonymous=true})
    local perform,complete=order.bind(input)
    local ops={}
    for _,kind in ipairs({"start","stop","barrier"}) do
        local operation=kind
        ops[operation]=function(name,value,row)
            return perform(operation,name,value,function(r,v,channel)
                return action(operation,r,v,channel,row)
            end)
        end
    end
    return ops,complete
end

-- derived rows name additional observations; source is context, not their deadline.
-- In particular baseline must NOT wait for its source hold Tick94.
-- before(row) qualifies applicable original After/Before/By/Tick/script metadata;
-- wait(row) owns non-lifecycle waits. Neither callback may manufacture evidence.
-- true denotes projection dispatch only; Launch/provider completion stays separate.
function execute(rows,ops,before,wait)
    assert(type(rows)=="table" and #rows>0 and type(ops)=="table","Projected operations required")
    assert(type(before)=="function" and type(wait)=="function","Original observation callbacks required")
    for _,row in ipairs(rows) do
        assert(before(row)==true,"Original step prerequisite unavailable")
        if row.kind=="observe" then
            assert(wait(row)==true,"Original scenario observation unavailable")
        else
            assert(type(ops[row.kind])=="function","Public lifecycle operation unavailable")
            ops[row.kind](row.role,row.value,row)
        end
    end
    return true
end
