-- Join B's original stdout baseline to the complete Host journal prefix.
local json = import("core.base.json", {anonymous=true})

function ready(obs, records, baseline, plan, now, deadline)
    local host_tick = records.Host.latest_tick
    assert(type(host_tick) == "number" and host_tick < plan.AnchorTick + 1214,
           "original Full publication missed B cutoff")
    assert(now < deadline, "original Full publication watchdog expired")

    local b = records.B
    assert(baseline.baseline and baseline.process == b.identity and baseline.epoch == b.baselineEpoch
           and baseline.tick <= plan.Signals["b-first-join"].ByTick, "different original Full B baseline")
    local admission = obs.admissions[baseline.epoch]
    local peer = admission and obs.decimal(admission.peer)
    local publication
    for _, row in ipairs(obs.journal) do
        if row.kind == "retiredPeer" and obs.decimal(row.epoch) == baseline.epoch then
            raise("original Full B audience retired")
        elseif row.kind == "publishState" then
            local epoch_matches = obs.decimal(row.epoch) == baseline.epoch
            local at_baseline = row.tick == baseline.tick
            if (epoch_matches and at_baseline) or (peer and obs.decimal(row.peer) == peer and at_baseline) then
                assert(admission and epoch_matches and obs.decimal(row.peer) == peer,
                       "contradictory original Full B publication")
                assert(not publication, "duplicate original Full B publication")
                publication = row
            elseif epoch_matches and row.tick > baseline.tick and not publication then
                raise("original Full B publication missing before a later row")
            end
        end
    end
    if not publication then return false end

    assert(type(admission.tick) == "number" and admission.tick <= baseline.tick
           and admission.sequence < publication.sequence, "original Full B publication chronology differs")
    local state = publication.state
    local owner = state.owner ~= json.purenull and obs.decimal(state.owner) or nil
    assert(obs.decimal(state.bodyId) == baseline.bodyId and owner == baseline.owner
           and obs.decimal(state.revision) == baseline.revision and state.contacts == baseline.contacts
           and obs.data.is_array(state.positionMm) and #state.positionMm == 3,
           "original Full B publication state differs")
    for i = 1, 3 do
        assert(state.positionMm[i] == baseline.positionMm[i], "original Full B publication state differs")
    end
    return obs.admissions[records.A.baselineEpoch] ~= nil and obs.commits[plan.AnchorSourceTick] ~= nil
end
