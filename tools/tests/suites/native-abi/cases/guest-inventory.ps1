param([hashtable] $State)

if (!$State.Ran.Count) { return 'results: no guest ran' }
Compare-Cases $State.Packages.Id $State.Ran.addon
foreach ($guest in $State.Ran) {
    if ($guest.result -cne 'pass') {
        # The worker names the case it stopped at. Preserve it over the generic child exit.
        $said = @($guest.log -clike 'Error: *')
        "results: $($guest.addon) $($guest.result): $(if ($said) { $said[0] } else { $guest.error })"
    }
}
