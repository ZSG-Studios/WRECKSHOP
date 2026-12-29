function run(t)
    local f = t.fixture("source_fixtures")
    local result = t.api.source_release(f.source, 7, "P42", "S7-Z8", f.proof)
    return result.State == "release-recorded" and result.Row == f.row
        and result.Pin == f.proof.RowPin and result.ProductVerdict == "failed"
end
