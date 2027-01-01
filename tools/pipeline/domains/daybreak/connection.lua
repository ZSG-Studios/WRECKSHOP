local path_guard=import("path_guard",{rootdir=os.scriptdir(),anonymous=true})
-- Private local-session custody. Only validated native control receipts are public.
-- The issuer creates the ticket file before it finishes writing it. Reading a
-- partial file costs two complete bindings and cannot succeed.
function ticket_complete(file,length)
    return os.isfile(file) and os.filesize(file)==length
end
local pcall = import("lib.lua.pcall", {anonymous=true})
local pipe = import("core.base.pipe", {anonymous=true})
local process = import("core.base.process", {anonymous=true})
local bytes = import("core.base.bytes", {anonymous=true})
-- Only handles returned by the imported sandbox pipe/process constructors.
-- Their close raises on failure and returns nothing; raw close clears cdata.
local function close_wrapped(handle,reason)
    assert(type(handle._close)=="function" and handle:cdata()~=nil,reason)
    local value=handle:close()
    assert(value==nil and handle:cdata()==nil,reason)
end

local function pin(s)
    return type(s)=="string" and #s==64 and s:match("^[0-9A-F]+$")
end
local function ordinary(file)
    assert(path.is_absolute(file) and not file:find("%z") and not file:find("$(",1,true),"nonordinary private path")
    path_guard.check(file,"redirected private path")
    return file
end
local function digest(raw)
    assert(type(raw)=="string","missing private digest input bytes")
    -- Xmake rejects zero-length byte buffers; an original empty quit file is
    -- valid material and still needs its exact standard SHA-256 custody pin.
    if raw=="" then return "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855" end
    return hash.sha256(bytes.new(raw)):upper()
end

-- Expected helper identity must originate in the independently reviewed setup.
-- Build's receipt/source/target verification does not supply that expected value.
function open(ctx,e,server,expected,deadline,original)
    -- Fixed source boundaries only. Last-entered is not a diagnosis or release.
    local function setup(stage,status)
        if type(ctx.launch_record)=="table" then
            ctx.launch_record.daybreakConnectionSetup={schemaVersion=1,stage=stage,status=status or "entered"}
        end
    end
    setup("input-contract")
    assert(ctx.host=="windows" and not ctx.slot and pin(expected) and type(deadline)=="number",
           "invalid primary private session")
    setup("build-import")
    local build=import("tools.pipeline.core.build",{rootdir=ctx.root,anonymous=true})
    local native=import("tools.pipeline.domains.launch.process",{rootdir=ctx.root,anonymous=true})
    local tracked, issued, ordinal, closed = {},0,{A=0,B=0},false
    local originals,expected_roles,uncertain={},{},{}
    local retained_io={} -- exclusive pending read/write storage, held through cleanup
    local request_deadline,cleanup_end,capability
    local cleaning=false
    -- Release compares one fixed identity before and after every file operation.
    -- A native holder over exactly what that comparison reads lets one complete
    -- comparison stand for the rest of that release. It admits nothing new.
    local cleanup_holder,release_record
    local cleanup_compared,holder_unconfirmed=false,false
    local qualification,control_exercise,controls,control_failed=nil,nil,0,false
    local pending_replies={}
    -- What this session itself set out to create: the exact bytes of each write,
    -- and whether its own provision child was started. A failed preparation can
    -- then remove its own output; every other unknown file is still preserved.
    local intended,adopting,provisioning={},{},false
    -- The replacement ticket's recorded name, when one was issued early.
    local early_file
    -- Set for good once a role input holder's close fails. The slot is already
    -- empty then, so the next release could not see it.
    local role_exit_unconfirmed=false
    assert(original and pin(original.image) and pin(original.receipt),"missing original provisioning identity")
    local original_image,original_receipt,original_exercise=original.image,original.receipt,original.exercise
    assert(not original_exercise or original_exercise=="FullDisplay" or original_exercise=="AddonDenial","invalid original reviewed control case")
    local original_root,original_work,original_server=ctx.root,ctx.work_dir,server
    setup("identity-imports")
    local private_build=import("tools.pipeline.domains.build.private_files",{rootdir=ctx.root,anonymous=true})
    local original_files=import("tools.pipeline.domains.build.files",{rootdir=ctx.root,anonymous=true})
    local identity=import("tools.pipeline.domains.gameplay.session.identity",{rootdir=ctx.root,anonymous=true})
    local json=import("core.base.json",{anonymous=true})
    local core=import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    setup("identity-codec")
    local lossless=identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),core)
    setup("environment-copy")
    local original_envs={};for key,value in pairs(e.envs) do original_envs[key]=value end
    local identity_ctx={root=ctx.root}
    local identity_env={host=e.host,exe_suffix=e.exe_suffix,target_triple=e.target_triple,
        files=e.files,rustc=e.rustc,linker=e.linker}
    -- Passive, same-clock, anonymous boundaries. These rows contain no
    -- private paths, command operands, payloads, identities or exception text.
    -- An unfinished row identifies the last observed boundary, not its cause.
    local function diagnostic(kind,parent)
        local record=ctx.launch_record
        if type(record)~="table" then return end
        if record.daybreakOperations==nil then record.daybreakOperations=core.array() end
        if type(record.daybreakOperations)~="table" then return end
        local row={schemaVersion=1,ordinal=#record.daybreakOperations+1,kind=kind,
            clock="xmake-os.mclock-ms",enteredMs=os.mclock(),status="entered",phases=core.array()}
        if parent then row.parentOrdinal=parent.ordinal end
        table.insert(record.daybreakOperations,row)
        return row
    end
    local function phase(row,name,status)
        if not row then return end
        row.stage=name;row.stageStatus=status
        table.insert(row.phases,{stage=name,status=status,atMs=os.mclock()})
    end
    local function returned(row)
        if row then row.status="returned";row.returnedMs=os.mclock() end
    end
    setup("original-root-ancestry")
    local root=ordinary(path.join(ctx.work_dir,"connection"))
    setup("original-work-ancestry")
    local work=ordinary(path.join(ctx.work_dir,"connection-work"))
    setup("original-directory-freshness")
    assert(not os.exists(root) and not os.exists(work),"preserving prior private session")
    setup("fresh-label")
    local label="live-"..hash.uuid4():gsub("-",""):lower()
    assert(#label<=40 and label:match("^[a-z0-9%-]+$"),"invalid fresh session label")
    local session=path.join(work,".data/tmp/connect-"..label)
    local function budget()
        local limit=cleaning and cleanup_end or (request_deadline and math.min(deadline,request_deadline) or deadline)
        assert(not closed and (cleaning or not ctx.cancelled()) and os.mclock()<limit,"private session deadline or cancellation")
        return math.max(1,math.min(10000,math.floor(limit-os.mclock())))
    end
    local function same_identity(observed,retained)
        for _,key in ipairs({"file","target","sha256","inputsSha256","manifestSha256","lockSha256","compilerSha256","linkerSha256"}) do
            assert(observed[key]==retained[key],"original cleanup helper identity changed")
        end
    end
    local function role_image_hash(file,original_hash)
        -- A failed gameplay result is distinct from actual cancellation. Reuse
        -- the prepared full-file hasher only while its real cancellation gate
        -- permits it; cancelled/unknown cleanup keeps the original read path.
        if e.role_hash_image and (not cleaning or ctx.cancelled()==false) then
            assert(ctx._launch_environment==e and e.role_hash_image==e.image,
                "original prepared role hashing owner changed")
            if not cleaning then return e.files.file_hash(file) end
            -- This is the same original cleanup allowance, never a new hash or
            -- session grace period. Restore the shared deadline even on refusal.
            local prior=e.role_hash_deadline
            e.role_hash_deadline=math.min(prior or cleanup_end,cleanup_end)
            local ok,value=pcall(e.files.file_hash,file)
            e.role_hash_deadline=prior
            assert(ok,"original prepared cleanup role hashing unavailable")
            return value
        end
        if original_hash then return original_hash(file) end
        return hash.sha256(file):upper()
    end
    -- A close that cannot be confirmed fails the release after removal; the
    -- holder releases itself.
    local function end_cleanup_hold()
        local holder=cleanup_holder
        cleanup_holder,cleanup_compared=nil,false
        if holder and not pcall(holder.close) then holder_unconfirmed=true end
    end
    -- False for a lost holder, a reported change or an answer slower than a
    -- complete comparison. Never an error. The caller then gives the holder up.
    local function cleanup_unchanged()
        local asked_at=os.mclock()
        local asked,same=pcall(cleanup_holder.check)
        return asked and same==true and os.mclock()-asked_at<2000
    end
    -- Everything the cleaning branch of binding() reads from disk. Without a
    -- holder, or after a refused hold, every cleaning binding stays complete.
    -- The role holder in private_files.lua also reads sources and engine state,
    -- which cleanup neither reads nor may require.
    local function begin_cleanup_hold()
        if not (capability and e.image) then return end
        local opened,holder=pcall(function()
            assert(hash.sha256(e.image)==e.identity,"role input holder image changed")
            return import("holder",{rootdir=path.join(ctx.root,"tools/pipeline/domains/launch/native"),
                anonymous=true}).open(ctx,e.image)
        end)
        if not opened then return end
        cleanup_holder=holder
        local held=pcall(function()
            for _,name in ipairs({"tools/pipeline/domains/daybreak/native",".cargo"}) do
                local folder=path.join(ctx.root,name)
                holder.hold("tree",folder)
                for _,file in ipairs(original_files.entries(folder)) do holder.hold("file",path.join(folder,file)) end
            end
            for _,name in ipairs({"game/shared/networking/connection/private_process.rs",
                    "game/shared/networking/connection/private_windows.rs",
                    "game/shared/networking/connection/private_unix.rs",
                    "tools/pipeline/domains/build/private_files.lua","tools/pipeline/domains/build/cargo.lua",
                    "tools/pipeline/backends/"..e.host.."/build.lua"}) do
                holder.hold("file",path.join(ctx.root,name))
            end
            for _,file in ipairs({server,server..".build.json",capability.worker,capability.selected.path,
                    path.absolute(e.rustc,ctx.root),path.absolute(e.linker,ctx.root)}) do
                holder.hold("file",file)
            end
            -- The first answer waits for the watches, before anything is read.
            assert(holder.check()==true,"cleanup inputs not held")
        end)
        if not held then end_cleanup_hold() end
    end
    local function count(name)
        if release_record then release_record[name]=release_record[name]+1 end
    end
    local function binding()
        budget()
        assert(ctx.root==original_root and ctx.work_dir==original_work and server==original_server and
            original.image==original_image and original.receipt==original_receipt,"original provisioning image changed")
        if cleaning then
            if cleanup_holder and cleanup_compared then
                if cleanup_unchanged() then count("heldBindings");return capability.selected end
                end_cleanup_hold()
            end
            assert(role_image_hash(server)==original_image,"original provisioning image changed")
            -- Cleanup consumes only the successful original handoff. This is a
            -- read-only identity comparison, never another admission after cancel.
            assert(capability and e.files.file_hash(server..".build.json")==original_receipt and
                role_image_hash(capability.worker,original_files.file_hash)==capability.workerSha256,"original cleanup custody changed")
            same_identity(private_build.identity(identity_ctx,identity_env,capability.selected.path),capability.identity)
            count("completeBindings")
            -- Reuse only a comparison the holder saw unchanged to its end.
            if cleanup_holder then
                if cleanup_unchanged() then cleanup_compared=true else end_cleanup_hold() end
            end
            return capability.selected
        end
        local selected=build.private_role(ctx,e,server,expected)
        assert(selected.receiptSha256==original_receipt,"original provisioning receipt changed")
        -- Build just freshly hashed this server against receipt.program. Join
        -- that actual observation to the independent original image through the
        -- exact immutable receipt; do not immediately hash the same PE twice.
        local proof_file=ordinary(server..".build.json")
        assert(os.isfile(proof_file),"original provisioning receipt missing")
        local proof_raw=io.readfile(proof_file,{encoding="binary"})
        assert(type(proof_raw)=="string" and digest(proof_raw)==selected.receiptSha256,
            "original provisioning receipt changed after verification")
        local proof=core.decode(proof_raw,"original provisioning image receipt")
        assert(proof.program==original_image,"original provisioning image changed")
        assert(selected.sha256==expected,"original helper handoff differs")
        if capability then
            assert(selected.path==capability.selected.path and selected.receiptSha256==capability.selected.receiptSha256,
                "original helper handoff replaced")
            -- Build.private_role has just recomputed every private identity field
            -- and compared it with the same immutable original receipt. Its
            -- verify(identity(...), row.privateHelper) plus the unchanged receipt
            -- proves the same_identity relation; do not immediately recompute
            -- that identical helper/source/compiler/linker identity a second time.
        else
            -- Retain the first independently checked identity for the distinct
            -- cleanup-only path, which still recomputes and compares it directly.
            local observed=private_build.identity(identity_ctx,identity_env,selected.path)
            assert(observed.sha256==expected and observed.sha256==selected.sha256,"original helper handoff differs")
            -- Bind this separate initial snapshot to ALL fields of the actual
            -- immutable receipt, not only its image digest. A changed source or
            -- toolchain during that snapshot must refuse before retaining it.
            local receipt_raw=io.readfile(server..".build.json",{encoding="binary"})
            assert(type(receipt_raw)=="string" and digest(receipt_raw)==original_receipt,
                "original helper identity receipt changed")
            local receipt=core.decode(receipt_raw,"original helper identity receipt")
            assert(type(receipt)=="table" and type(receipt.privateHelper)=="table",
                "original helper identity receipt missing")
            same_identity(observed,receipt.privateHelper)
            local envs={};for key,value in pairs(selected.envs) do envs[key]=value end
            local worker=path.join(path.directory(server),"wreckshop-worker"..e.exe_suffix)
            capability={selected={path=selected.path,sha256=selected.sha256,receiptSha256=selected.receiptSha256,envs=envs},
                identity=observed,worker=worker,workerSha256=e.files.file_hash(worker)}
        end
        return capability.selected
    end
    local function own(file)
        ordinary(file)
        assert(file==root or file:sub(1,#root+1)==root..path.sep() or
               file==session or file:sub(1,#session+1)==session..path.sep(),"private path escapes original session")
        return file
    end
    local function operation(file,mode,payload,parent)
        assert(table.empty(uncertain),"original private custody unresolved; no new operation")
        local observed=parent and diagnostic("PrivateOperation",parent) or nil
        phase(observed,"preconditions","entered")
        file=own(file);payload=payload or ""
        assert(#payload<=4096 and (mode=="directory" or mode=="read" or mode=="write" or mode=="remove" or mode=="remove-directory"),"private operation outside bounds")
        assert(not cleaning or (mode=="read" and (tracked[file] or adopting[file]) or mode=="remove" and tracked[file] or mode=="remove-directory" and (file==root or file==session)),
            "cleanup cannot acquire or publish private state")
        phase(observed,"preconditions","returned")
        phase(observed,"original-binding","entered")
        local selected=binding()
        phase(observed,"original-binding","returned")
        local operation_end=math.min(cleaning and cleanup_end or deadline,os.mclock()+10000,cleaning and cleanup_end or (request_deadline or deadline))
        local function operation_budget()
            budget();assert(os.mclock()<operation_end,"private operation exceeded original child deadline")
            return math.max(1,math.floor(operation_end-os.mclock()))
        end
        local ends,child,done = {},nil,false
        local terminal_status,terminal_streams;local transport_drained=false
        local buffer,error_buffer=bytes(4097),bytes(4097)
        retained_io[#retained_io+1]=buffer;retained_io[#retained_io+1]=error_buffer
        local raw,error_raw="",""
        -- Match the reviewed public Windows original-handle wait/close path.
        -- A scheduled wait(0) otherwise suspends without a timer in pinned Xmake.
        local function child_call(action)
            if ctx.host=="windows" then return coroutine.wrap(action)() end
            return action()
        end
        local function pair(mode)
            assert(mode=="BA" or mode=="AB","invalid original stdio pipe mode")
        local r,w=pipe.openpair(mode,8192)
            assert(r and w,"private pipe acquisition failed")
            table.insert(ends,r);table.insert(ends,w)
            return r,w
        end
        local ok,result=pcall(function()
            phase(observed,"pipe-acquisition","entered")
            -- TBox ignores pair modes on Windows; native adapter handles overlapped IO.
            -- Installed pipe.lua: BA=blocking reader, AB=blocking writer.
            local input,writer=pair("BA");local reader,output=pair("AB");local errors,error_writer=pair("AB")
            phase(observed,"pipe-acquisition","returned")
            local vars={}
            for k,v in pairs(original_envs) do vars[k]=v end
            vars.WRECKSHOP_PRIVATE_PATH=file;vars.WRECKSHOP_PRIVATE_MODE=mode
            vars.WRECKSHOP_PRIVATE_INPUT_LENGTH=tostring(#payload)
            local envs={};for k,v in pairs(vars) do table.insert(envs,k.."="..v) end;table.sort(envs)
            phase(observed,"child-start","entered")
            child=assert(process.openv(selected.path,{"--single"},{curdir=ctx.root,envs=envs,stdin=input,stdout=output,stderr=error_writer}),"private child unavailable")
            phase(observed,"child-start","returned")
            phase(observed,"input-completion","entered")
            local function close_input(endpoint,name)
                phase(observed,name,"entered")
                close_wrapped(endpoint,"private input endpoint close failed")
                local value=nil
                if observed then
                    observed.closeResult={stage=name,type=type(value),
                        status="confirmed-closed"}
                end
                assert(endpoint:cdata()==nil,"private input endpoint close failed")
                phase(observed,name,"returned")
            end
            close_input(input,"input-reader-close")
            -- Keep parent server-writer copies: TBox close disconnects the child.
            if #payload>0 then
                local request_bytes=bytes(payload);retained_io[#retained_io+1]=request_bytes
                assert(writer:write(request_bytes,{block=true,timeout=operation_budget()})==#payload,"private input incomplete")
            end
            -- Request writer closes only after native consumed-input acknowledgement.
            phase(observed,"input-publication","returned")
            phase(observed,"terminal-and-output","entered")
            local eof=false
            local input_ack=false;local ack="private-input-consumed\n"
            local error_eof=false
            local function receive_error()
                operation_budget()
                local n,detail=errors:read(error_buffer,4097,{block=false})
                assert(type(n)=="number" and not(n<0 and detail~=nil),"private error stream read failed")
                if n<0 then error_eof=true
                elseif n>0 then
                    error_raw=error_raw..error_buffer:str(1,n)
                    if #error_raw>512 and observed then
                        observed.nativeFailure="native-signal-oversized"
                        observed.nativeSignal={form="oversized",eof=false}
                    end
                    assert(#error_raw<=512,"private error stream oversized")
                end
                return n
            end
            local function receive()
                operation_budget()
                local n,detail=reader:read(buffer,4097,{block=false})
                -- The second result is a bytes view on success, an error string on failure.
                assert(type(n)=="number" and not (n<0 and detail~=nil),"private output read failed")
                if n<0 then eof=true
                elseif n>0 then
                    raw=raw..buffer:str(1,n)
                    if not input_ack and #raw>=#ack and raw:sub(1,#ack)==ack then
                        raw=raw:sub(#ack+1);input_ack=true
                        close_input(writer,"request-writer-close")
                        if observed then observed.inputAcknowledged=true end
                        phase(observed,"input-completion","returned")
                    end
                    assert(#raw<=4096,"private output oversized")
                end
                return n
            end
            while true do
                operation_budget()
                if not eof then receive() end
                if not error_eof then receive_error() end
                local ended,status=child_call(function() return child:wait(0) end)
                if ended==1 then
                    -- A genuine terminal remains known even if status or drain
                    -- rejects the operation. Do not kill an already ended child.
                    done=true;terminal_status=status
                    phase(observed,"child-terminal","observed")
                    phase(observed,"output-drain","entered")
                    if observed then observed.childStatus={type=type(status),result=type(status)=="number" and (status==0 and "zero" or "nonzero") or "unavailable"} end
                    local streams={{reader=reader,writer=output,buffer=buffer,raw=raw,limit=4096},
                        {reader=errors,writer=error_writer,buffer=error_buffer,raw=error_raw,limit=512}}
                    local drain=import("pipe_drain",{rootdir=os.scriptdir(),anonymous=true})
                    terminal_streams=streams
                    local flushed,exit_stage,exit_kind=drain.completion(status)
                    if observed then
                        observed.nativeOutputCompletion=flushed and "confirmed" or "unavailable"
                        observed.nativeExitStage=exit_stage;observed.nativeExitKind=exit_kind
                    end
                    if not flushed then
                        if observed then
                            observed.nativeOutputCompletion="unavailable"
                            observed.nativeExitKind=exit_kind
                        end
                        uncertain[#uncertain+1]={endpoints=ends};ends={};error_raw=""
                    end
                    drain.after_terminal(
                        streams,operation_budget,function(endpoint)
                            close_wrapped(endpoint,"original terminal writer close unresolved")
                        end,flushed)
                    raw,error_raw=streams[1].raw,streams[2].raw;eof,error_eof=true,true;transport_drained=true
                    if observed then
                        local entry,body=error_raw:match("^(private%-file%-entry:single\r?\n)(.*)$")
                        local signal_body=entry and body or error_raw
                        observed.rustEntry=entry and "observed-single-entry" or "unavailable"
                        if #raw>0 then observed.stdoutBytes=#raw end
                        local exit=status
                        if type(exit)=="number" and exit<0 then exit=exit+4294967296 end
                        if exit==0 then observed.exitKind="zero"
                        elseif exit==1 then observed.exitKind="helper-failure-status"
                        elseif exit==101 then observed.exitKind="rust-panic-status"
                        elseif type(exit)=="number" and exit>=3221225472 and exit<=4294967295 then
                            observed.exitKind="windows-status-range-unresolved"
                        else observed.exitKind="unexpected-status" end
                        local category=signal_body:match("^private%-file%-failure:([a-z%-]+)\r?\nnative private file worker refused; evidence preserved\r?\n$")
                        local permitted={invocation=true,["entry-write"]=true,["input-length"]=true,["input-buffer-guard"]=true,["input-ack-write"]=true,["input-eof"]=true,["input-path"]=true,["input-mode"]=true,["input-bytes"]=true,
                            ["native-operation"]=true,["directory-ancestry"]=true,["directory-descriptor"]=true,
                            ["directory-path-encoding"]=true,["directory-create"]=true,["directory-open-validation"]=true,
                            ["directory-open-ancestry"]=true,["directory-open-encoding"]=true,["directory-open"]=true,
                            ["directory-metadata"]=true,["directory-standard-information"]=true,
                            ["directory-expected-descriptor"]=true,["directory-observed-descriptor"]=true,
                            ["directory-descriptor-comparison"]=true,["output-bound"]=true,["output-write"]=true}
                        local stages={"invocation","entry-write","input-path","input-mode","input-bytes","native-operation",
                            "directory-ancestry","directory-descriptor","directory-path-encoding","directory-create","directory-open-validation",
                            "directory-open-ancestry","directory-open-encoding","directory-open","directory-metadata","directory-standard-information",
                            "directory-expected-descriptor","directory-observed-descriptor","directory-descriptor-comparison","output-bound","output-write","input-length","input-buffer-guard","input-ack-write","input-eof"}
                        local base,family
                        if type(exit)=="number" and exit%1==0 then
                            if exit>=40 and exit<40+#stages then base,family=40,"native-error-reported"
                            elseif exit>=104 and exit<104+#stages then base,family=104,"native-error-report-unavailable"
                            elseif exit>=168 and exit<168+#stages then base,family=168,"caught-panic-at-boundary"
                            elseif exit>=216 and exit<216+#stages then base,family=216,"native-output-flush-unavailable" end
                        end
                        if base then
                            observed.nativeExitStage=stages[exit-base+1]
                            observed.nativeExitKind=family
                            observed.exitKind=family
                            -- Status channel is diagnostic, never substitute stderr/entry proof.
                            observed.nativeChannels=category and category==observed.nativeExitStage and
                                "consistent" or "no-matching-stream-category"
                        end
                        observed.nativeSignal={bytes=#error_raw,eof=error_eof,
                            form=signal_body=="" and "absent" or category and
                                (permitted[category] and "fixed-category" or "unknown-category") or "unexpected-output"}
                        observed.nativeFailure=status==0 and "none" or category and permitted[category] and category or
                            (signal_body=="" and "native-signal-absent" or "native-signal-unexpected")
                        -- Windows may fail before Rust main can emit a category.
                        -- Match the installed Xmake process.lua's documented status;
                        -- never query dependency names or publish exit/error contents.
                        if status==-1073741515 or status==3221225781 then
                            observed.nativeStartup="loader-dependency-unavailable"
                        elseif type(status)=="number" and status~=0 then
                            observed.nativeStartup="nonzero-origin-unresolved"
                        else observed.nativeStartup="no-startup-failure-established" end
                    end
                    error_raw="" -- never publish opaque stderr or error details
                    phase(observed,"output-drain","returned")
                    phase(observed,"child-status","entered")
                    if observed then
                        observed.childStatus={type=type(status),
                            result=type(status)=="number" and
                                (status==0 and "zero" or "nonzero") or "unavailable"}
                    end
                    assert(type(status)=="number" and status==0,"private child refused")
                    assert(input_ack,"private input consumption not acknowledged")
                    phase(observed,"child-status","returned")
                    return raw
                end
                assert(ended==0,"private child wait failed")
                budget();os.sleep(1)
            end
        end)
        if observed and not ok then observed.failureStage=observed.stage end
        phase(observed,"original-child-cleanup","entered")
        local cleanup=table.empty(uncertain)
        local cleanup_end=os.mclock()+2000 -- one original wait/drain allowance
        if child then
            if not done then
                local waited,status=pcall(function()
                    child:kill()
                    local ended,code=child_call(function() return child:wait(math.max(0,math.floor(cleanup_end-os.mclock()))) end)
                    assert(ended==1,"private child cleanup terminal unresolved")
                    return code
                end)
                cleanup=cleanup and waited
                if waited then done=true;terminal_status=status end
            end
            if done and table.empty(uncertain) and not transport_drained then
                local drain=import("pipe_drain",{rootdir=os.scriptdir(),anonymous=true})
                local flushed,stage,kind=drain.completion(terminal_status)
                local streams=terminal_streams or {{reader=ends[3],writer=ends[4],buffer=buffer,raw=raw,limit=4096},
                    {reader=ends[5],writer=ends[6],buffer=error_buffer,raw=error_raw,limit=512}}
                local drained=false
                if flushed then
                    drained=pcall(drain.after_terminal,streams,function()
                        assert(os.mclock()<cleanup_end,"original private cleanup drain deadline")
                    end,function(endpoint) close_wrapped(endpoint,"original cleanup writer close unresolved") end,true)
                end
                if observed then observed.cleanupTransport={completion=flushed and "confirmed" or "unavailable",stage=stage,kind=kind,drained=drained} end
                if not flushed or not drained then
                    uncertain[#uncertain+1]={endpoints=ends,streams=streams};ends={}
                    cleanup=false -- termination is not flush or actual EOF proof
                else transport_drained=true end
            end
            if done or cleanup then
                local released=pcall(function() child_call(function() close_wrapped(child,"private child close unresolved") end) end);cleanup=cleanup and released
                if not released then table.insert(uncertain,{child=child,endpoints=ends});ends={} end
            else
                -- Keep the original handle/endpoints. Unknown terminal is never cleanup success.
                table.insert(uncertain,{child=child,endpoints=ends});ends={}
            end
        end
        for _,endpoint in ipairs(ends) do
            if endpoint:cdata() then
                local released=pcall(function() close_wrapped(endpoint,"private endpoint close unresolved") end);cleanup=cleanup and released
                if not released then table.insert(uncertain,{endpoints={endpoint}}) end
            end
        end
        phase(observed,"original-child-cleanup",cleanup and "returned" or "unavailable")
        if observed then
            observed.cleanupStatus=cleanup and "returned" or "unavailable"
            if not cleanup and not observed.failureStage then observed.failureStage="original-child-cleanup" end
        end
        if cleanup then for key in pairs(retained_io) do retained_io[key]=nil end end
        assert(ok and cleanup,"private operation or cleanup failed; state preserved")
        phase(observed,"original-recheck","entered")
        binding()
        phase(observed,"original-recheck","returned")
        returned(observed)
        return result
    end
    local function remember(file,parent)
        local raw=operation(file,"read",nil,parent)
        local sha=digest(raw)
        assert(not tracked[file] or tracked[file]==sha,"changed private output preserved")
        tracked[file]=sha
        return raw
    end
    local function write(file,raw,parent)
        phase(parent,"request-creation","entered")
        assert(not os.exists(file) and not tracked[file],"private output already exists")
        intended[file]=digest(raw)
        operation(file,"write",raw,parent)
        phase(parent,"request-creation","returned")
        phase(parent,"request-verification","entered")
        assert(remember(file,parent)==raw,"private publication differs")
        phase(parent,"request-verification","returned")
    end
    local object={directory=session,working=work,label=label}
    -- Retain actual unresolved handles even if preparation cannot return a provider.
    setup("custody-installation")
    assert(not ctx.daybreak_private_custody,"original private custody already allocated")
    ctx.daybreak_private_custody=object
    object.unresolved=uncertain
    object.transportBuffers=retained_io
    -- From a role request to its native acquisition one complete verification
    -- is reused while the native holder keeps its inputs unchanged. A planned
    -- replacement window extends that until the named role is acquired.
    -- reverify() releases the holder and repeats the complete check.
    local hold_until
    -- The Full control block and B's clean quit run under one planned hold.
    local window
    function object.open_control_window(planned_ms,times)
        assert(not cleaning,"cleanup cannot hold role inputs")
        window=window or import("control_window",{rootdir=os.scriptdir(),anonymous=true}).new(private_build,ctx,e,binding)
        window.open(planned_ms,times)
    end
    -- Releases the hold and repeats the complete check.
    function object.close_control_window(times)
        assert(window,"no open control window")
        window.close(times)
    end
    function object.begin_start(through)
        assert(not cleaning,"cleanup cannot hold role inputs")
        if window then window.refuse_start() end
        hold_until=through or hold_until
        private_build.begin_role_start(ctx,e)
    end
    -- Whether an earlier role's hold still covers `through`.
    function object.holding(through)
        return hold_until==through and e.role_start~=nil
    end
    local function end_start()
        hold_until=nil
        if window then window.drop() end
        local closed_role,problem=pcall(private_build.end_role_start,e)
        if not closed_role then role_exit_unconfirmed=true;raise("%s",problem) end
    end
    -- The replacement window ends its hold here, so a failed close is kept.
    object.release_role_hold=end_start
    function object.held_program(file)
        return private_build.held_program(e,file)
    end
    function object.reverify()
        -- An open control window ends only through close_control_window.
        if window then window.refuse_start() end
        end_start()
        binding()
        return true
    end
    -- Paired release performs the same package and private-file checks while
    -- one newly owned native holder keeps their inputs unchanged. This is not
    -- a ticket cache: the caller still issues and verifies the original ticket
    -- after its actual A-exit/cutoff checks, and publishes only at that boundary.
    local paired_connect_active,paired_connect_failed
    local paired_connect_attempted={}
    function object.with_paired_connection(role,action)
        assert(not cleaning and not paired_connect_failed and not role_exit_unconfirmed and not holder_unconfirmed,
            "paired connection custody unavailable")
        assert((role=="A" or role=="B") and type(action)=="function" and
            not paired_connect_attempted[role],"paired connection scope reused or invalid")
        if window then window.refuse_start() end
        assert(not paired_connect_active and not e.role_start and not hold_until,
            "paired connection cannot replace an existing input hold")
        paired_connect_attempted[role]=true
        local observed=diagnostic("PairedConnection")
        if observed then observed.role=role end
        local owned
        paired_connect_active=true
        local accepted,result=pcall(function()
            phase(observed,"holder-acquisition","entered")
            private_build.begin_role_start(ctx,e)
            owned=e.role_start
            assert(owned,"paired connection needs a role input holder")
            phase(observed,"holder-acquisition","returned")
            phase(observed,"complete-binding","entered")
            binding()
            private_build.confirm_role_start(e)
            phase(observed,"complete-binding","returned")
            phase(observed,"original-release-sequence","entered")
            local released=action()
            assert(released==true,"paired connection sequence did not complete")
            phase(observed,"original-release-sequence","returned")
            phase(observed,"held-input-confirmation","entered")
            assert(e.role_start==owned,"paired connection input hold replaced")
            private_build.confirm_role_start(e)
            phase(observed,"held-input-confirmation","returned")
            return released
        end)
        -- Never close a foreign or replaced holder. A failed owned close stays
        -- sticky even if the primary operation has already failed.
        local closed,close_problem=true,nil
        if owned then
            phase(observed,"owned-holder-close","entered")
            if e.role_start~=owned then
                closed,close_problem=false,"paired connection input hold ended or replaced"
            else
                closed,close_problem=pcall(private_build.end_role_start,e)
            end
            if not closed then role_exit_unconfirmed=true end
            phase(observed,"owned-holder-close",closed and "returned" or "failed")
        end
        paired_connect_active=nil
        if accepted and closed then
            accepted,result=pcall(function()
                phase(observed,"complete-closing-binding","entered")
                binding()
                phase(observed,"complete-closing-binding","returned")
                return result
            end)
        end
        if observed then
            observed.holderClosed=closed
            if accepted and closed then returned(observed)
            else observed.status="failed";observed.failedMs=os.mclock() end
        end
        if not accepted or not closed then paired_connect_failed=true end
        if not accepted then raise("%s",result) end
        assert(closed,"paired connection holder close unconfirmed: "..tostring(close_problem))
        return result
    end
    function object.expect(role)
        assert(not cleaning,"cleanup cannot acquire a role");budget()
        assert(not expected_roles[role] and not originals[role],"original role request reused")
        expected_roles[role]=true
    end
    -- Registered no-game fixture: exactly two original directory operations.
    -- No endpoint, role expectation, credential, provision or issuance is used.
    function object.directory_original_fixture()
        assert(ctx.daybreak_directory_fixture==true and ctx.name=="launch-entry" and ctx.offline==true and
            not ctx.slot and not os.getenv("WRECKSHOP_VALIDATION_SLOT") and object.endpoint==nil and
            table.empty(expected_roles) and table.empty(originals) and issued==0 and not cleaning,
            "unselected original directory fixture")
        local parent=diagnostic("DirectoryFixture")
        assert(parent,"original fixture diagnostics required")
        local first=#ctx.launch_record.daybreakOperations+1
        assert(operation(root,"directory",nil,parent)=="","directory helper output differed")
        local positive=ctx.launch_record.daybreakOperations[first]
        assert(positive and positive.kind=="PrivateOperation" and positive.status=="returned" and
            positive.cleanupStatus=="returned" and positive.childStatus.result=="zero" and
            positive.rustEntry=="observed-single-entry" and positive.inputAcknowledged==true and os.isdir(root),
            "original directory positive incomplete")
        local second=#ctx.launch_record.daybreakOperations+1
        local accepted=pcall(operation,root,"directory","",parent)
        local negative=ctx.launch_record.daybreakOperations[second]
        assert(not accepted and negative and negative.kind=="PrivateOperation" and
            negative.failureStage=="child-status" and negative.childStatus.type=="number" and
            negative.childStatus.result=="nonzero" and negative.rustEntry=="observed-single-entry" and
            negative.inputAcknowledged==true and negative.nativeFailure=="directory-create" and negative.nativeExitStage=="directory-create" and
            negative.nativeExitKind=="native-error-reported" and negative.nativeChannels=="consistent" and
            negative.nativeSignal.form=="fixed-category" and negative.nativeSignal.eof==true and
            negative.cleanupStatus=="returned" and table.empty(uncertain),
            "original existing-directory refusal incomplete")
        returned(parent)
        return {positive=true,existingTargetRefused=true,originalTerminalsAndDrains=true}
    end
    function object.binding_cost_fixture()
        assert(ctx.daybreak_binding_fixture==true and ctx.name=="launch-entry" and ctx.scope=="case" and
            (ctx.cases[1].id=="private-helper-binding-cost" or ctx.cases[1].id=="private-helper-binding-cost-held") and
            ctx.offline==true and not ctx.slot and
            not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT") and object.endpoint==nil and
            table.empty(expected_roles) and table.empty(originals) and table.empty(tracked) and issued==0 and not cleaning,
            "unselected original binding cost fixture")
        local setup=diagnostic("BindingCostSetup")
        assert(operation(root,"directory",nil,setup)=="","binding fixture directory failed")
        local response=path.join(root,"response.data")
        local reply=string.rep("R",2064)
        write(response,reply,setup)
        returned(setup)
        local parent=diagnostic("BindingCost")
        assert(parent,"binding fixture observation missing")
        local first=#ctx.launch_record.daybreakOperations+1
        local request=path.join(root,"request.data")
        write(request,string.rep("Q",78),parent)
        assert(remember(response,parent)==reply,"original binding response differs")
        assert(digest(operation(response,"read",nil,parent))==tracked[response],"original binding verification differs")
        local last=#ctx.launch_record.daybreakOperations
        assert(last-first+1==4,"original binding operation count differs")
        local total,binding=0,0
        for index=first,last do
            local row=ctx.launch_record.daybreakOperations[index]
            assert(row.parentOrdinal==parent.ordinal and row.kind=="PrivateOperation" and row.status=="returned" and
                row.cleanupStatus=="returned" and row.childStatus.result=="zero" and
                row.rustEntry=="observed-single-entry" and row.inputAcknowledged==true,
                "original binding operation incomplete")
            total=total+row.returnedMs-row.enteredMs
            local entered={};local count=0
            for _,point in ipairs(row.phases) do
                if point.stage=="original-binding" or point.stage=="original-recheck" then
                    if point.status=="entered" then entered[point.stage]=point.atMs
                    elseif point.status=="returned" then
                        assert(entered[point.stage] and point.atMs>=entered[point.stage],"invalid binding clock")
                        binding=binding+point.atMs-entered[point.stage];count=count+1
                    end
                end
            end
            assert(count==2,"missing original pre/post binding")
        end
        returned(parent)
        return {operations=4,bindings=8,elapsedMs=parent.returnedMs-parent.enteredMs,
            operationMs=total,bindingMs=binding,otherMs=total-binding}
    end
    -- WS-266: a first start of this image can take longer than a private child's
    -- 10 s. Start it once, refused by its argument parser before any role code,
    -- under its own limit, before a private file exists. The 10 s are unchanged.
    local SERVER_START_MS=60000
    local function start_server_once()
        budget()
        local selected=binding()
        local limit=math.min(deadline,request_deadline or deadline)
        local started=os.mclock()
        local ran,row=pcall(native.run,ctx,{argv={server,"--provision"},cwd=ctx.work_dir,envs=selected.envs,
            dir=path.join(ctx.work_dir,"server-start"),
            timeout_ms=math.max(1,math.min(SERVER_START_MS,math.floor(limit-started))),deadline=deadline,
            verify=function() binding() end,allow_failure=true})
        if ctx.launch_record then ctx.launch_record.serverStartMs=os.mclock()-started end
        -- A cancellation or an ended session keeps its own failure.
        budget()
        if not (ran and row.code==1 and row.stderr:find("usage: wreckshop --provision",1,true)) then
            -- The launcher keeps its own kind in the process row. The session's
            -- failure code is read from launch_failure before the raised text.
            ctx.launch_failure="server image not ready"
            raise("server image not ready")
        end
    end
    local function publish_session(endpoint,observed)
        setup("prepare-server-start")
        start_server_once()
        setup("prepare-directory")
        operation(root,"directory",nil,observed)
        setup("prepare-work-directory")
        os.mkdir(path.join(work,".data/tmp"))
        local request=path.join(root,"provision.toml")
        setup("prepare-request")
        write(request,'label = "'..label..'"\nendpoint = "'..endpoint..'"\nplayers = [1, 2]\n',observed)
        setup("prepare-helper-binding")
        local selected=binding()
        setup("prepare-native-provision")
        provisioning=true
        native.run(ctx,{argv={server,"--provision",request},cwd=work,envs=selected.envs,
            dir=path.join(ctx.work_dir,"provision"),timeout_ms=budget(),deadline=deadline,
            verify=function() binding() end,logs_only=true})
        setup("prepare-original-output-retention")
        for _,name in ipairs({"server.bin","client-0.token","client-1.token","tickets.list"}) do remember(path.join(session,name),observed) end
        setup("prepare-policy-publication")
        write(path.join(session,"policy.toml"),"movement = true\nread_x = true\ncontact = true\n",observed)
        setup("prepare-qualification")
        qualification=os.getenv("WRECKSHOP_LOCAL_QUALIFICATION")
        assert(not qualification or qualification=="1","invalid local qualification opt-in")
        setup("prepare-issuer-publication")
        write(path.join(session,"issuer.toml"),"version = 1\nqualification = "..(qualification=="1" and "true" or "false").."\n",observed)
    end
    function object.prepare(endpoint)
        setup("prepare-input-contract")
        local observed=diagnostic("Preparation")
        assert(not cleaning and object.endpoint==nil,"original preparation reused");budget()
        -- Native parser remains authoritative. Only the original explicit loopback intent enters it.
        assert(type(endpoint)=="string" and endpoint:match("^127%.0%.0%.1:%d+$"),"explicit loopback endpoint required")
        local port=tonumber(endpoint:match(":(%d+)$"));assert(port and port>=1 and port<=65535,"invalid local port")
        object.endpoint=endpoint
        -- One preparation makes two dozen bindings of the same inputs. Verify
        -- them once and let the native holder keep them unchanged until return.
        -- Without a holder every binding stays complete.
        private_build.begin_role_start(ctx,e)
        local ok,failure=pcall(publish_session,endpoint,observed)
        local closed_hold,hold_failure=pcall(end_start)
        if not ok then raise("%s",failure) end
        if not closed_hold then raise("%s",hold_failure) end
        returned(observed)
        setup("prepare-return","returned")
        return object
    end
    local reservations={}
    function object.reserve(player,attempt)
        budget()
        assert(not cleaning and object.endpoint and attempt==1 and issued==0 and
            (player=="A" or player=="B") and not reservations[player],"invalid original paired reservation")
        local index=player=="A" and 1 or 2
        local file=path.join(session,"issued-"..index..".token")
        assert(not os.exists(file) and not tracked[file],"paired reservation already populated")
        reservations[player]=file
        return file
    end
    -- The replacement ticket RejoinVariant issues before B is lost. Its name is
    -- recorded, absent, before the request: the Host may write it while the issue
    -- fails, and release then adopts and removes it. It is also removed last.
    function object.issue_early(player,attempt)
        assert(not early_file,"private issuance order refused")
        local file=path.join(session,"issued-"..(issued+1)..".token")
        assert(not os.exists(file) and not tracked[file],"fresh ticket output already exists")
        early_file=file
        return object.issue(player,attempt)
    end
    function object.issue(player,attempt)
        local observed=diagnostic("Issue")
        if observed then
            local public=ctx.launch_record.daybreakIssueObservation
            if type(public)=="table" and public.schemaVersion==1 then observed.publicObservation=public end
        end
        phase(observed,"preconditions","entered")
        assert(not cleaning,"cleanup cannot issue a role");budget()
        assert(ordinal[player] and attempt==ordinal[player]+1 and attempt<=4 and issued<8,"private issuance order refused")
        local next=issued+1
        local file=path.join(session,"issued-"..next..".token")
        assert(not reservations[player] or reservations[player]==file,"original paired issuance order changed")
        assert(not os.exists(file),"fresh ticket output already exists")
        local reference="issue-"..hash.uuid4():gsub("-",""):lower()
        phase(observed,"preconditions","returned")
        write(path.join(session,"issue-"..next..".request"),"player = "..(player=="A" and "1" or "2").."\nordinal = "..attempt..'\nevidence_id = "'..reference..'"\n',observed)
        local end_at=math.min(deadline,os.mclock()+10000)
        request_deadline=end_at
        local prefix=object.endpoint.."\n"
        phase(observed,"response-wait","entered")
        local ok,result=pcall(function()
            while true do
                budget()
                if ticket_complete(file,#prefix+2048) then
                    phase(observed,"response-read","entered")
                    local read,raw=pcall(operation,file,"read",nil,observed)
                    assert(table.empty(uncertain),"original private custody unresolved; response polling refused")
                    if read then phase(observed,"response-read","returned") end
                    phase(observed,"response-verification","entered")
                    if read and #raw==#prefix+2048 and raw:sub(1,#prefix)==prefix then
                        assert(not tracked[file],"fresh native ticket reused")
                        tracked[file]=digest(raw)
                        phase(observed,"response-verification","returned")
                        return true
                    end
                end
                assert(os.mclock()<end_at,"fresh native ticket deadline exceeded")
                os.sleep(20)
            end
        end)
        request_deadline=nil
        phase(observed,"response-wait",ok and result==true and "returned" or "unavailable")
        if not ok or result~=true then phase(observed,"response-unavailable","observed") end
        assert(ok and result==true,"fresh native ticket not completed within original deadline")
        issued=next;ordinal[player]=attempt
        returned(observed)
        return file,reference
    end
    -- Qualification is an explicit original case, never selected by a receipt
    -- or inferred from the ordinary Full mode. One outstanding effect, no retry.
    local exercises={
        FullDisplay={"addon-disabled","movement-denied","grants-restored","expired-generation",
            "bad-second-command","bad-worker-reply","worker-interrupted","fresh-worker-control"},
        AddonDenial={"addon-disabled","movement-denied","position-hidden","contact-hidden","grants-restored",
            "expired-generation","bad-second-command","bad-worker-reply","worker-interrupted","fresh-worker-control"}}
    local scopes={
        ["addon-disabled"]="nativeHostOperation",["movement-denied"]="nativeHostOperation",
        ["position-hidden"]="nativeHostOperation",["contact-hidden"]="nativeHostOperation",["grants-restored"]="nativeHostOperation",
        ["expired-generation"]="armedHostValidatorFixture",["bad-second-command"]="armedHostValidatorFixture",
        ["bad-worker-reply"]="armedHostValidatorFixture",["worker-interrupted"]="armedOwnedWorkerLoss",
        ["fresh-worker-control"]="recoveryReady"}
    local evidence_root
    local function positive(value)
        local decimal=identity.decimal(value)
        assert(decimal~="0","nonpositive original control identity")
        return decimal
    end
    function object.control(name,before,host,exercise)
        -- active() refuses if the window's hold was ended or replaced.
        if not (window and window.active()) then end_start() end
        local observed=diagnostic("Control")
        if observed then
            observed.nativeApplication="unavailable"
            local public=ctx.launch_record.daybreakControlObservation
            if type(public)=="table" and public.schemaVersion==1 then observed.publicObservation=public end
        end
        phase(observed,"preconditions","entered")
        assert(not cleaning and not control_failed and qualification=="1" and
            os.getenv("WRECKSHOP_LOCAL_QUALIFICATION")=="1","qualification unavailable or original control already failed")
        budget()
        local ids=exercises[exercise]
        local index=controls+1
        assert(ids and original_exercise==exercise and original.exercise==original_exercise and index<=#ids and ids[index]==name and
            (not control_exercise or control_exercise==exercise) and type(before)=="number" and
            before>0 and before%1==0 and before<=9007199254740991,"frozen original control order or cutoff refused")
        local retained=originals.Host
        assert(retained and retained.record==host and host.role=="Host" and host.pid==retained.pid and
            host.run==retained.run and host.session==retained.session and host.identity==retained.identity and
            host.directory==retained.directory and host.native_capture==retained.capture,"original Host control association changed")
        local running=core.read(path.join(retained.directory,"running.json"))
        assert(running.schema==1 and running.pid==retained.pid and running.capture==retained.capture,
            "original Host control acquisition changed")
        local pid,run,session_id,capture=positive(retained.pid),positive(retained.run),positive(retained.session),positive(retained.identity)
        local request=path.join(session,"control-"..index..".request")
        local reply=path.join(session,"control-"..index..".reply")
        assert(not os.exists(reply) and not tracked[reply] and not pending_replies[reply],"original control reply reused")
        phase(observed,"preconditions","returned")
        control_exercise=exercise;control_failed=true
        -- Retain the expected output before publication. Unknown, late or
        -- replaced bytes are not adopted during cleanup merely because named.
        pending_replies[reply]=true
        write(request,'control = "'..name..'"\nbefore_tick = '..identity.decimal(before)..'\n',observed)
        request_deadline=math.min(deadline,os.mclock()+10000)
        phase(observed,"response-wait","entered")
        local ok,raw=pcall(function()
            while true do
                budget()
                if os.exists(reply) then
                    phase(observed,"response-read","entered")
                    local raw=operation(reply,"read",nil,observed)
                    phase(observed,"response-read","returned")
                    return raw
                end
                os.sleep(20)
            end
        end)
        request_deadline=nil
        phase(observed,"response-wait",ok and "returned" or "unavailable")
        if not ok then phase(observed,"response-unavailable","observed") end
        assert(ok,"original native control reply unavailable within deadline; state preserved")
        phase(observed,"response-verification","entered")
        local proof=lossless.decode(raw,"original native control receipt")
        local fields={Control=true,Tick=true,EvidenceId=true,Status=true,EffectiveMask=true,WorkerIncarnation=true,
            ServerPid=true,RunId=true,SessionId=true,ProcessIdentity=true,Reason=true,Scope=true}
        assert(lossless.is_object(proof),"native control receipt is not an object")
        local count=0
        for key in pairs(proof) do assert(fields[key],"unexpected native control receipt field");count=count+1 end
        assert(count==12,"native control receipt fields incomplete")
        local tick=identity.decimal(proof.Tick)
        assert(proof.Control==name and type(proof.ServerPid)=="number" and proof.ServerPid<=4294967295 and
            positive(proof.ServerPid)==pid and positive(proof.RunId)==run and positive(proof.SessionId)==session_id and
            positive(proof.ProcessIdentity)==capture and proof.EvidenceId=="host-control-"..pid.."-"..index.."-"..tick and
            type(proof.EffectiveMask)=="number" and proof.EffectiveMask%1==0 and proof.EffectiveMask>=0 and proof.EffectiveMask<=7 and
            proof.Scope==scopes[name] and (proof.Status=="applied" or proof.Status=="unavailable"),
            "native control receipt differs from original Host, control or scope")
        if proof.WorkerIncarnation~=json.purenull then positive(proof.WorkerIncarnation) end
        assert(proof.Reason==json.purenull or type(proof.Reason)=="string","native control receipt reason is not typed")
        assert(proof.Status~="applied" or proof.Reason==json.purenull,"native applied receipt has a refusal reason")
        assert(not tracked[reply],"original native control reply already retained")
        tracked[reply]=digest(raw)
        phase(observed,"response-verification","returned")
        phase(observed,"receipt-retention","entered")
        -- Publish only this verified first-party receipt, verbatim. The native
        -- identity remains native; the retained public occurrence is separate.
        budget()
        if not evidence_root then
            evidence_root=ordinary(path.join(original_work,"connection-evidence"))
            assert(not os.exists(evidence_root),"preserving original control evidence")
            os.mkdir(evidence_root)
        end
        local public=ordinary(path.join(evidence_root,"control-"..index..".json"))
        assert(not os.exists(public),"preserving original public control receipt")
        io.writefile(public,raw,{encoding="binary"})
        assert(io.readfile(public,{encoding="binary"})==raw,"retained native control receipt differs")
        local sha=digest(raw)
        assert(hash.sha256(public):upper()==sha,"retained native control receipt digest differs")
        proof.originalRaw=raw;proof.originalRef=public..":1";proof.sha256=sha;proof.sourcePath=public;proof.beforeTick=before
        phase(observed,"receipt-retention","returned")
        -- Native application becomes known only from this verified, publicly
        -- retained receipt. A late applied receipt is still a failed control.
        if observed then
            observed.receipt={tick=proof.Tick,originalRef=proof.originalRef,sha256=sha,status=proof.Status}
            observed.nativeApplication=proof.Status
        end
        phase(observed,"original-cutoff","entered")
        -- A genuine unavailable or late receipt remains public failure evidence.
        local cutoff=identity.decimal(before)
        assert(#tick<#cutoff or (#tick==#cutoff and tick<cutoff),"native control receipt missed original cutoff; evidence retained")
        assert(proof.Status=="applied","original native control unavailable; evidence retained")
        phase(observed,"original-cutoff","returned")
        controls=index;control_failed=false
        returned(observed)
        return proof
    end
    function object.verify(file)
        -- Attribution of the existing original read only; no operand or digest
        -- crosses the diagnostic boundary. A failed check never returns credit.
        local observed=diagnostic("Verify")
        phase(observed,"original-tracked-verification","entered")
        assert(tracked[file] and digest(operation(file,"read",nil,observed))==tracked[file],"private custody changed")
        phase(observed,"original-tracked-verification","returned")
        returned(observed)
        return true
    end
    function object.write(file,raw) write(file,raw) end
    function object.read(file) return remember(file) end
    function object.register(record)
        assert(not cleaning,"cleanup cannot admit a role")
        assert(expected_roles[record.role] and not originals[record.role] and record.directory==path.join(ctx.work_dir,record.role),"original native role reused")
        local row=core.read(path.join(record.directory,"running.json"))
        assert(row.schema==1 and row.pid==record.pid and type(row.capture)=="string" and #row.capture==32,"original native acquisition missing")
        originals[record.role]={record=record,capture=row.capture,pid=row.pid,directory=record.directory,
            run=record.run,session=record.session,identity=record.identity}
        -- Asked for every role while its PID exists. The image was opened
        -- before this start first hashed it. Without a hold the launcher row
        -- gets no imageHold, and a lost holder raises.
        local kept=record.image and private_build.held_image(e,record.image)
        local released=not hold_until or record.role==hold_until
        if released and not kept then private_build.confirm_role_start(e) end
        if kept and ctx.launch_record then
            for _,attempt in ipairs(ctx.launch_record.processes or {}) do
                if attempt.capture==row.capture then
                    attempt.imageHold={status="held",sha256=kept.sha256,pid=row.pid,
                        sinceMs=kept.sinceMs,acquiredMs=os.mclock()}
                end
            end
        end
        if released then end_start() end
        -- This original child already exists. Retain its actual acquisition
        -- before admission can refuse on cancellation/deadline; refusal grants
        -- no new operation and cannot erase an original cleanup obligation.
        budget()
        return true
    end
    function object.closed_roles(only,purpose)
        assert(purpose==nil or purpose=="failed-teardown","invalid original closure purpose")
        local rows={}
        for role,original_role in pairs(originals) do
          if not only or only==role then
            local dir=original_role.directory
            assert(not os.islink(dir),"original native role directory redirected")
            local running=core.read(path.join(dir,"running.json"))
            local row=core.read(path.join(dir,"terminal.json"))
            assert(running.capture==original_role.capture and running.pid==original_role.pid and row.schema==1 and
                row.pid==original_role.pid and row.cleanup_failed==false and
                core.is_array(row.remaining) and type(row.held)=="boolean","original native terminal/cleanup missing")
            if purpose=="failed-teardown" then
                -- Preserve PRE-stop held/remaining. Disposal needs the separate
                -- actual native POST-stop fact, never a reconstructed boolean.
                assert(row.post_stop_job_empty==true and row.accounting_complete==true,
                    "original post-stop native disposal unconfirmed")
                if role=="Host" then
                    local checked=import("worker_completion",{rootdir=os.scriptdir(),anonymous=true}).check_disposal(
                        {hostPresent=true,hostAccounting=row})
                    assert(checked.ok,"original post-stop Host disposal unqualified")
                end
            else
                assert(row.held==false and #row.remaining==0,"original native terminal/cleanup missing")
            end
            local observed=row.capture_status
            assert(observed and observed.capture==original_role.capture and observed.pid==original_role.pid and
                observed.schema==1 and observed.final==true and core.is_array(observed.streams) and #observed.streams==2,
                "original native stream closure missing")
            for i,name in ipairs({"stdout","stderr"}) do
                local stream=observed.streams[i];local log=path.join(dir,name..".log")
                assert(stream.name==name and stream.state=="closed" and type(stream.bytes)=="number" and
                    stream.bytes>=0 and stream.bytes%1==0 and not os.islink(log) and os.isfile(log) and
                    os.filesize(log)==stream.bytes,"original native stream extent differs after closure")
            end
            rows[role]=row
          end
        end
        return rows
    end
    -- Stage names and clock values only, so a live run shows its margin.
    local function release_stage(name)
        if not release_record then return end
        local now=os.mclock()
        local last=release_record.stages[#release_record.stages]
        if last and not last.endedMs then last.endedMs=now end
        if name then
            release_record.stage=name
            table.insert(release_record.stages,{stage=name,startedMs=now})
        end
    end
    local function release_session(purpose)
        -- Fixed source boundary only; never an exception, resource identity or
        -- release verdict. Keep preparation's original report unchanged.
        local release_observed=diagnostic("Release")
        release_record=nil;holder_unconfirmed=false
        if type(ctx.launch_record)=="table" then
            release_record={schemaVersion=1,stage="input-contract",status="entered",
                completeBindings=0,heldBindings=0,stages=core.array()}
            ctx.launch_record.daybreakConnectionRelease=release_record
        end
        release_stage("input-contract")
        assert(purpose==nil or purpose=="failed-teardown","invalid original release purpose")
        assert(not closed,"original cleanup already completed")
        -- First, so no refusal below can leave a holder. An unconfirmed holder
        -- exit never blocks credential removal; it fails the release after it.
        local holder_closed=pcall(end_start)
        if not cleanup_end then cleanup_end=os.mclock()+30000 end
        if release_record then release_record.allowanceEndMs=cleanup_end end
        assert(os.mclock()<cleanup_end,"original cleanup allowance expired; state preserved")
        release_stage("private-child-custody")
        assert(table.empty(uncertain),"original private child terminal unresolved; state preserved")
        release_stage("original-acquisitions")
        local completion=import("worker_completion",{rootdir=os.scriptdir(),anonymous=true})
        for role in pairs(expected_roles) do
            -- Failed teardown may dispose of credentials for a role that
            -- provably never reached native start. Success still needs all.
            assert(originals[role] or purpose=="failed-teardown" and
                completion.unspawned_role(path.join(original_work,role),ctx.unspawned_roles),
                "original requested role has no retained acquisition/closure; state preserved")
        end
        release_stage("original-terminal-and-drain")
        local rows=object.closed_roles(nil,purpose)
        if originals.Host then assert(rows.Host.accounting_complete==true,"original Host worker accounting incomplete") end
        -- The original cleanup allowance is separate from the expired operation
        -- or session. It starts once, cannot be renewed, and only removes exact
        -- retained bytes after every original writer has genuinely closed.
        cleaning=true
        budget()
        release_stage("original-cleanup-hold")
        begin_cleanup_hold()
        release_stage("original-helper-binding")
        if capability then binding() end
        -- A preparation that stopped early has files this session made but never
        -- read back. Adopt them: a write only with its exact intended bytes, the
        -- provision's four fixed names only once its child is proven ended.
        release_stage("original-own-output")
        local own={}
        for file,sha in pairs(intended) do own[file]=sha end
        if early_file then own[early_file]=false end
        local provision_record=path.join(ctx.work_dir,"provision","terminal.json")
        if provisioning and os.isfile(provision_record) then
            local row=core.read(provision_record)
            if row.cleanup_failed==false and row.post_stop_job_empty==true then
                for _,name in ipairs({"server.bin","client-0.token","client-1.token","tickets.list"}) do
                    own[path.join(session,name)]=false
                end
            end
        end
        for file,sha in pairs(own) do
            if not tracked[file] and os.isfile(file) then
                adopting[file]=true
                local found=digest(operation(file,"read",nil,release_observed))
                assert(not sha or found==sha,"changed private output preserved")
                tracked[file]=found
            end
        end
        release_stage("original-private-content")
        for _,dir in ipairs({root,session}) do
            assert(not os.exists(dir) or os.isdir(dir),"private directory replaced by non-directory; preserved")
            if os.isdir(dir) then
                assert(not os.islink(dir),"private cleanup directory redirected")
                assert(#os.dirs(path.join(dir,"*"))==0,"unknown private directory preserved")
                for _,file in ipairs(os.files(path.join(dir,"*"))) do assert(tracked[file],"unknown private content preserved") end
            end
        end
        -- Native normal shutdown can remove its own original credentials first.
        -- Only still-present, independently retained exact bytes may be unlinked here.
        release_stage("original-content-verification")
        for file,sha in pairs(tracked) do
            if os.exists(file) then assert(digest(operation(file,"read",nil,release_observed))==sha,"changed private output preserved") end
        end
        release_stage("original-content-removal")
        -- The role input holder refuses removal of the ticket it keeps. A holder
        -- whose exit is unconfirmed must not leave any other credential on disk.
        local order=early_file and import("early_ticket",{rootdir=os.scriptdir(),anonymous=true})
            .removal_order(tracked,early_file) or table.keys(tracked)
        for _,file in ipairs(order) do
            local sha=tracked[file]
            if os.exists(file) then
                assert(digest(operation(file,"read",nil,release_observed))==sha,"replaced private output preserved")
                operation(file,"remove",nil,release_observed)
            end
        end
        release_stage("original-directory-removal")
        for _,dir in ipairs({session,root}) do if os.isdir(dir) then operation(dir,"remove-directory",nil,release_observed) end end
        release_stage("original-cleanup-hold-end")
        end_cleanup_hold()
        closed=true;ctx.daybreak_private_custody=nil
        assert(holder_closed and not holder_unconfirmed and not role_exit_unconfirmed,
            "role input holder exit unconfirmed; it releases itself")
        returned(release_observed)
        release_stage(nil)
        if release_record then release_record.stage="release-return";release_record.status="returned" end
        return true
    end
    function object.release(purpose)
        local ok,value=pcall(release_session,purpose)
        -- Every refusal ends the holder too.
        end_cleanup_hold()
        if not ok then
            local last=release_record and release_record.stages[#release_record.stages]
            if last and not last.endedMs then last.endedMs=os.mclock() end
            raise("%s",value)
        end
        return value
    end
    if type(ctx.launch_record)=="table" then
        ctx.launch_record.daybreakConnectionSetup={schemaVersion=1,stage="provider-return",status="returned"}
    end
    return object
end
