foreach ($file in @($products.Module) + @($products.Payload) | Sort-Object -Unique) {
    Test-BuildPaths ([IO.Path]::GetRelativePath($exports, $file).Replace('\', '/')) ([IO.File]::ReadAllBytes($file))
}
