-- live-compare and the full-display review take only a file that a passed
-- live-normalize run recorded under `key` in its launcher manifest. The records
-- beside the file bind its bytes; a hand-made file has none.
function read(file,src,data,leaf,key)
    assert(path.filename(file)==leaf,"The subject is not a live-normalize output.")
    local raw,pin=src.read(file)
    local function record(name)
        local found=path.join(path.directory(file),name)
        assert(os.isfile(found),"Missing launcher record beside the subject.")
        local text,sha=src.read(found)
        return data.decode(text,name),sha
    end
    local receipt=record("result.json")
    local launcher,sha=record("launcher.json")
    assert(receipt.launcher=="launcher.json" and receipt.result=="pass" and receipt.exitCode==0 and
        launcher.command=="live-normalize" and launcher.result=="pass","The run did not pass.")
    assert(receipt.launcherSha256==sha,"The launcher manifest differs from the run result.")
    local made=launcher[key]
    assert(data.is_object(made) and made.file==leaf and made.sha256==pin,
        "The subject differs from the run's recorded output.")
    return raw,pin
end
