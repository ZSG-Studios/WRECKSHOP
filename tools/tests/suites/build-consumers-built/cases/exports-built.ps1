foreach ($product in $products) {
    Compare-BuiltExports "movement-$($product.Language)" ([IO.File]::ReadAllBytes($product.Module)) $product.Kind $list
}
