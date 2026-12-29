param($copy, $list)
Edit-File "$copy/$register" 'Recreate the interaction and instanced drone blend as a public package with WESL. No host gameplay script.' ''
Assert-Findings (Get-Findings $copy $list) "consumers: register disposition changed for $source"
