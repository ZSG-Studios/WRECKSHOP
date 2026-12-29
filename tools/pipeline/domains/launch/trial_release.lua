-- Consume an independently reviewed release. Only the selected route supplies image paths.
local bytes = import("core.base.bytes", {anonymous = true})
local release_keys = {"Schema", "Commit", "SourceSha256", "Feature", "NormalBefore", "Mismatch", "NormalAfter"}
local role_keys = {"Role", "Features", "Path", "Length", "Sha256", "ProjectSchema"}

local function exact(data, row, keys)
    if not data.is_object(row) then return false end
    local count = 0
    for _ in pairs(row) do count = count + 1 end
    if count ~= #keys then return false end
    for _, key in ipairs(keys) do
        if row[key] == nil then return false end
    end
    return true
end

local function digest(value)
    return type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$") and not value:match("^0+$")
end

local function client(stage)
    local normal
    for _, row in ipairs(stage.Programs) do
        if row.Role == "client" then
            if normal then return nil end
            normal = row
        end
    end
    return normal
end

function verify(ctx, flags, trial, stage, source)
    local opts = {rootdir = ctx.root, anonymous = true}
    local data = import("tools.pipeline.core.data", opts)
    local pins = import("tools.pipeline.domains.launch.pins", opts)
    local function check(ok, message)
        if not ok then
            ctx.launch_failure = message
            raise("%s", message)
        end
    end
    local name, expected = flags["trial-mismatch-release"], flags["trial-mismatch-release-sha256"]
    check(type(name) == "string" and name:match("%S") and type(expected) == "string" and
          #expected == 64 and expected:match("^%x+$"), "Missing reviewed mismatch release or SHA-256")
    local file = path.absolute(name, ctx.root)
    expected = expected:upper()
    local original = pins.file_identity(file)
    check(original.length > 0 and original.sha256 == expected, "Mismatch release differs from its reviewed digest")
    local raw = io.readfile(file, {encoding = "binary"})
    check(#raw == original.length and hash.sha256(bytes(raw)):upper() == expected and utf8.len(raw),
          "Changed or invalid UTF-8 mismatch release")
    local release = data.decode(raw, "trial mismatch release")
    -- All non-string values in this schema are positive JSON integers. After
    -- strict decoding, exclude decimal or exponent spellings such as 3.0 or 3e0.
    local tokens = raw:gsub("\\.", "_"):gsub('"[^"]*"', "")
    check(not tokens:find("[^%s,:{}%d]") and exact(data, release, release_keys) and release.Schema == 1 and
          release.Commit == source.Commit and release.SourceSha256 == source.SourceSha256 and
          release.Feature == "gameplay-trial" and trial.feature == release.Feature and
          trial.projectSchema == 3 and trial.mismatchSchema == 4 and stage.ProjectIdentity.Schema == 3,
          "Reviewed role release does not match the selected source, stage and trial route")

    local before, mismatch, after = release.NormalBefore, release.Mismatch, release.NormalAfter
    for _, row in ipairs({before, mismatch, after}) do
        check(exact(data, row, role_keys) and type(row.Length) == "number" and row.Length > 0 and
              row.Length % 1 == 0 and row.Length < 9223372036854775808.0 and digest(row.Sha256),
              "Malformed selected role release record")
    end
    local normal = client(stage)
    check(normal and normal.Path == trial.programs.client and normal.Sha256 == stage.ArtifactSha256.client,
          "Selected stage has no exact normal-client publication")
    for _, row in ipairs({before, after}) do
        check(row.Role == "client" and row.Features == "client,gameplay-trial" and
              row.ProjectSchema == trial.projectSchema and row.Path == normal.Path and
              row.Length == normal.Length and row.Sha256 == normal.Sha256,
              "Paired normal-client publications differ from the selected stage")
    end
    check(mismatch.Role == "incompatible-client" and mismatch.Features == "test-incompatible-client,gameplay-trial" and
          mismatch.ProjectSchema == trial.mismatchSchema and mismatch.Path == trial.mismatchClient,
          "Expected the separate schema-4 mismatch client publication")
    for _, sha in pairs(stage.ArtifactSha256) do
        check(mismatch.Sha256 ~= sha, "Mismatch publication duplicates a selected stage artifact")
    end
    local image = pins.file_identity(path.join(ctx.root, trial.mismatchClient))
    check(image.sha256 == mismatch.Sha256 and image.length == mismatch.Length,
          "Mismatch publication differs from the reviewed role release")
    local current = pins.file_identity(file)
    check(current.length == original.length and current.sha256 == expected, "Reviewed mismatch release changed")
    return {TrialMismatchSha256 = image.sha256, TrialMismatchReleaseSha256 = expected}
end
