function check(ctx, row, spec)
    assert(row.id == "selected-row-envelope" and spec.acceptedLength == 8192 and spec.refusedLength == 8193,
        "Unexpected selected row boundary fixture")
    local selected = import("tools.pipeline.domains.gameplay.trial.selected_row", {rootdir = ctx.root, anonymous = true})
    local header = '{"kind":"authorityCapture"}\n'
    local tail = '{"kind":"end"}\n'
    local prefix = '{"kind":"laneCommit","padding":"'
    local suffix = '"}\n'
    local function record(length)
        return prefix .. string.rep("x", length - #prefix - #suffix) .. suffix
    end
    local valid, oversized = record(spec.acceptedLength), record(spec.refusedLength)
    local offset = #header
    local raw = header .. valid .. tail
    assert(selected.valid_length(#valid) and selected.read(raw, offset, #valid) == valid,
        "Exact 8192-byte row with LF must be returned byte for byte")
    assert(not selected.valid_length(#oversized)
        and selected.read(header .. oversized .. tail, offset, #oversized) == nil,
        "Coherent 8193-byte row must be refused")
    local split = valid:sub(1, 64) .. "\n" .. valid:sub(66)
    assert(#split == #valid and selected.read(header .. split .. tail, offset, #split) == nil,
        "A delimiter before the declared row end must be refused")
    assert(selected.read(raw, offset + 1, #valid - 1) == nil, "Wrong starting byte must be refused")
    assert(selected.read(raw, offset, #valid - 1) == nil, "Length excluding the delimiter must be refused")
    assert(selected.read(raw, offset, 0) == nil, "An empty row must be refused")
    return {result = "pass", acceptedBytes = #valid, refusedOversizedBytes = #oversized,
        earlyDelimiterRefused = true, wrongStartRefused = true, missingDelimiterRefused = true, emptyRefused = true}
end
