param([hashtable] $State)

$guest = $State.Guest
$lists = $State.Lists
if ($lists.Count -ne 1) { return "results: $guest printed $($lists.Count) case lists" }
$ran = $lists[0]
$problems = @(Compare-Cases @($State.Expected | ForEach-Object { "$($guest): $_" }) @($ran | ForEach-Object { "$($guest): $_" }))
if ($problems) { return $problems }
for ($index = 0; $index -lt $State.Expected.Count; $index++) {
    if ($ran[$index] -cne $State.Expected[$index]) {
        return "results: $guest ran $($ran[$index]) where $($State.Expected[$index]) belongs"
    }
}
