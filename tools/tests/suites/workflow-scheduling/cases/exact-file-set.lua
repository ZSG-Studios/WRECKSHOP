function run(t)
    local composed, decomposed = "src/\195\169.rs", "src/e\204\129.rs"
    local files = t.api.file_set({composed, decomposed, "SRC\\\195\169.rs"})
    return #t.api.sorted_keys(files) == 2 and files[composed] == true and files[decomposed] == true
end
