$output = (Invoke-Wreckshop '--catalog').Output
Assert-None (Test-Output $output $inventory.Catalog 'catalog')
$changed = $output.Substring($output.IndexOf("`n") + 1)
Assert-Caught (Test-Output $changed $inventory.Catalog 'catalog') "catalog differs: $($changed.Replace("`n", ' | '))"
'catalog-changed'
