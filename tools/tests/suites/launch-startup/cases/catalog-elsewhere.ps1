# The workspace owns TEMP and all output; only the child working directory is external.
$elsewhere = [Environment]::SystemDirectory
$relative = [IO.Path]::GetRelativePath($root, $elsewhere)
if (!([IO.Path]::IsPathFullyQualified($relative) -or $relative -eq '..' -or $relative.StartsWith('..\'))) {
    throw 'The catalog working directory is inside the repository.'
}
for ($item = [IO.DirectoryInfo]::new($elsewhere); $item; $item = $item.Parent) {
    if (!$item.Exists -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "The catalog working directory is missing or linked: $($item.FullName)"
    }
}
Assert-Catalog @() $inventory.Catalog $elsewhere
'catalog-elsewhere'
