-- The replacement ticket (B:2) that RejoinVariant issues before B is lost, so the
-- replacement start does not wait for it. Design: ticket-design.md, option 1.
-- The Host's admission ledger is the guarantee. These checks refuse early and
-- record what the journal can and cannot show.
local LIFE,MARGIN=60,15

function slot(mode)
    assert(mode=="RejoinVariant","pre-issued replacement ticket outside RejoinVariant")
    local held,taken
    return {
        hold=function(ticket)
            assert(not held and ticket,"pre-issued replacement ticket unavailable or reused")
            held=ticket
        end,
        take=function()
            assert(held and not taken,"pre-issued replacement ticket unavailable or reused")
            taken=true;return held
        end,
        held=function() return held end}
end

-- issued_at is read before the request is written, so it is never later than the token.
function check_life(issued_at,now)
    assert(issued_at+LIFE-now>=MARGIN,"pre-issued replacement ticket life too short")
end

local function player_of(admissions,epoch,decimal)
    local old=assert(admissions[epoch],"pre-issued replacement ticket observation missing")
    return decimal(old.player)
end

local function rows_of(journal,kind,player,decimal)
    local rows={}
    for _,row in pairs(journal) do
        if row.kind==kind and decimal(row.player)==player then table.insert(rows,row) end
    end
    table.sort(rows,function(a,b) return a.sequence<b.sequence end)
    return rows
end

function check_before_start(journal,admissions,epoch,decimal)
    local player=player_of(admissions,epoch,decimal)
    for _,row in ipairs(rows_of(journal,"retiredPeer",player,decimal)) do
        assert(decimal(row.epoch)~=epoch,"original B retired before the replacement start")
    end
    for _,row in ipairs(rows_of(journal,"admittedPeer",player,decimal)) do
        assert(decimal(row.epoch)==epoch,"replacement ticket admitted before the replacement start")
    end
end

-- Only for the complete, closed journal.
function verify(journal,admissions,old_epoch,new_epoch,issue,bound_reference,decimal)
    local player=player_of(admissions,old_epoch,decimal)
    local admitted=rows_of(journal,"admittedPeer",player,decimal)
    assert(#admitted==2 and decimal(admitted[1].epoch)==old_epoch and decimal(admitted[2].epoch)==new_epoch,
        "pre-issued replacement ticket admissions differ")
    local retired={}
    for _,row in ipairs(rows_of(journal,"retiredPeer",player,decimal)) do
        if decimal(row.epoch)==old_epoch then table.insert(retired,row) end
    end
    assert(issue and bound_reference==issue.evidenceId and issue.evidenceId~=issue.firstEvidenceId,
        "pre-issued replacement ticket binding differs")
    -- hostTick is read before the request, so it alone allows a later issue.
    -- The rows behind readTick were scanned before B existed, so they precede
    -- B's admission; an issue made after the loss reads a later tick.
    assert(#retired==1 and issue.hostTick<=retired[1].tick and issue.hostTick<admitted[2].tick and
        issue.readTick<=admitted[1].tick,"pre-issued replacement ticket order differs")
    return {preIssued=true,evidenceId=issue.evidenceId,issuedAt=issue.issuedAt,issuedHostTick=issue.hostTick,
        responseReadHostTick=issue.readTick,lossTick=retired[1].tick,admissionTick=admitted[2].tick,
        limits={"a connection that used the ticket without being admitted would not be seen",
            "No one may cite this run as proof that the ticket was unused.",
            "This run does not show a fresh ticket being issued after the loss."}}
end

-- Cleanup only. Every recorded private file, with the ticket the role input
-- holder keeps last: a holder whose exit is unconfirmed refuses only its removal.
function removal_order(tracked,last)
    local order={}
    for file in pairs(tracked) do
        if file~=last then table.insert(order,file) end
    end
    if last and tracked[last] then table.insert(order,last) end
    return order
end
