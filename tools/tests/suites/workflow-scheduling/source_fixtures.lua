-- The terminal row sits below a short preview of the active reservations.
function create(t)
    local f = {}
    f.row = "2001-01-02 00:02 UTC · MAIN P42 SOURCE RELEASED. Z8 terminal 00:01:00Z rc=1 launcher."
    f.proof = {
        Stage = 7, Generation = "P42", Producer = "S7-Z8",
        RowPin = t.api.pin(f.row), RecordPin = t.api.pin("Synthetic terminal record"),
        Terminal = true, LastConsumer = true, Released = true,
        LauncherExit = 1, ProductVerdict = "failed"
    }
    f.marker = "23:59 UTC Original reservation"
    function f.with_row(text)
        local queue = t.queue:gsub(f.marker, ("00:00 UTC Other reservation\n"):rep(30) .. text, 1)
        return queue
    end
    f.moved = f.with_row(f.row)
    f.source = t.api.view(f.moved, 7)
    function f.reconciles(reason, view, evidence, stage, generation, producer)
        local result = t.api.source_release(view, stage or 7, generation or "P42",
                                            producer or "S7-Z8", evidence or f.proof)
        return result.State == "reconcile" and result.Reason == reason
    end
    return f
end
