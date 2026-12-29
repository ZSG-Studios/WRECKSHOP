local directory = [[## Role directory
| Team | Role | Primary responsibility |
| --- | --- | --- |
| Core | one | First owner |
| QA | two | Second owner |
| Workflow | three | Workflow owner |
| Control | Voice | Planning |
| Control | Daybreak | Lead |]]

local roster = [[## Codex threads
| WRECKSHOP · Core · one | `thread-1` | model | root |
| WRECKSHOP · QA · two | `thread-2` | model | root |
| WRECKSHOP · Voice | `thread-v` | model | root |
| WRECKSHOP · Daybreak · Lead | `thread-d` | model | root |
## Warden workflow support
| WRECKSHOP · Workflow · three | `thread-3` | model | root |]]

local function atomic(row, reason, recheck)
    row.Parallel = {
        Assignment = row.Id, Parent = row.EligibleOwners[1], Mode = "atomic",
        Reason = reason, Recheck = recheck
    }
end

-- Supply synthetic queue, roster and directory texts even on recovery.
function create(t)
    local a = {Id = "A", EligibleOwners = {"one"}, WritePaths = {"src/a.rs"}, Requires = t.api.array(), InputPin = t.scope}
    local b = {Id = "B", EligibleOwners = {"two", "three"}, WritePaths = {"src/b.rs"},
               Requires = {"S7-Z8/attempt-2/release"}, InputPin = t.waiterPin}
    local c = {Id = "C", EligibleOwners = {"one"}, HelperEligible = true,
               WritePaths = {"src/c.rs"}, Requires = t.api.array(), InputPin = t.other}
    atomic(a, "One writer updates the reservation check in src/a.rs", "S7-A-WRITER-RELEASED")
    atomic(b, "One edit binds src/b.rs to the released attempt", "S7-B-INPUT-CHANGED")
    atomic(c, "One writer updates the helper claim in src/c.rs", "S7-C-CLAIM-RELEASED")
    local claim_a = {Id = "A", Owner = "one", Helper = false, WritePaths = {"src/a.rs"}}
    local claim_b = {Id = "B", Owner = "two", Helper = false, WritePaths = {"src/b.rs"}}
    local claim_c = {Id = "C", Owner = "one", Helper = true, WritePaths = {"src/c.rs"}}
    local review = {
        Stage = 7, QueuePin = t.api.pin(t.queue), RosterPin = t.api.pin(roster),
        Reconciled = true, SourceAllowed = true, Work = {a, b}, Claims = t.api.array(), Completed = {},
        ReservedPaths = {"SRC\\A.RS"}, AvailableOwners = {"one", "two", "three"},
        UnavailableOwners = t.api.array(), OwnerFacts = {"verified"}, Released = {"S7-Z8/attempt-1/release"},
        HelperOnlyParents = t.api.array(), HelperSlots = {}, FreeHelpers = 0, Events = t.api.array()
    }
    local f = {review = review, queue = t.queue, roster = roster, directory = directory, a = a, b = b, c = c,
               claim_a = claim_a, claim_c = claim_c, null = import("core.base.json", {anonymous = true}).purenull}

    function f.split()
        review.Work = {a, c}
        review.ReservedPaths = t.api.array()
        a.Parallel = {Assignment = "AC", Parent = "one", Mode = "slice",
                      Deliverable = "Reservation check in src/a.rs"}
        c.Parallel = {Assignment = "AC", Parent = "one", Mode = "slice",
                      Deliverable = "Helper claim update in src/c.rs"}
        review.HelperSlots = {one = 1}
        review.FreeHelpers = 1
    end

    function f.pending()
        review.Released = {"S7-Z8/attempt-2/release"}
        review.ReservedPaths = t.api.array()
        review.Claims = {claim_a, claim_b}
    end

    function f.limited()
        f.pending()
        review.Claims = {claim_a}
        review.UnavailableOwners = {"two"}
        review.Completed = {B = b.InputPin}
        review.Work = {a, b, c}
        review.AvailableOwners = {"three"}
        review.HelperOnlyParents = {"one"}
    end

    function f.recovered()
        f.limited()
        review.Claims = {claim_a, claim_c}
    end

    function f.contested()
        f.recovered()
        review.Work = {
            {Id = "D", EligibleOwners = {"three"}, WritePaths = {"SRC\\C.RS"}, Requires = t.api.array(), InputPin = t.scope},
            {Id = "E", EligibleOwners = {"three"}, WritePaths = {"src/e.rs"}, Requires = t.api.array(), InputPin = t.scope},
            {Id = "F", EligibleOwners = {"three"}, WritePaths = {"SRC\\E.RS"}, Requires = t.api.array(), InputPin = t.scope},
            {Id = "G", EligibleOwners = {"three"}, WritePaths = t.api.array(), Requires = t.api.array(), InputPin = t.scope}
        }
        atomic(review.Work[1], "One edit targets the claimed src/c.rs", "S7-D-WRITER-RELEASED")
        atomic(review.Work[2], "One writer updates the declaration in src/e.rs", "S7-E-DECLARATION-RELEASED")
        atomic(review.Work[3], "One edit targets the same declaration through SRC/E.RS", "S7-F-OVERLAP-RESOLVED")
        atomic(review.Work[4], "One reviewer checks the current input pin", "S7-G-PIN-CHANGED")
    end

    function f.turn()
        if type(f.queue) ~= "string" or type(f.roster) ~= "string" or type(f.directory) ~= "string" then
            raise("Missing fixture text")
        end
        return t.api.turn(review, f.previous, f.queue, f.roster, f.directory)
    end

    function f.save()
        local prior = f.turn()
        if prior.Reconcile or not prior.Checkpoint or prior.Checkpoint.Settled ~= true then
            raise("Expected a settled fixture checkpoint")
        end
        f.previous = prior.Checkpoint
    end

    function f.held()
        local result = f.turn()
        return result.Reconcile == true and result.Plan == nil and result.Checkpoint == nil
    end

    return f
end
