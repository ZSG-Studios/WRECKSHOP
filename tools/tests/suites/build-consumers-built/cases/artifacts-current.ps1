foreach ($product in $products) {
    $id = "movement-$($product.Language)"
    try { $built = Get-ConsumerGuestReceipt $root $inventory $product }
    catch { $_.Exception.Message; continue }
    Compare-GuestToolIdentity $product $built $guestPins $odinExecutable
    foreach ($pair in @(@($product.Payload, $built.artifactSha256), @($product.Module, $built.moduleSha256))) {
        if (!(Test-Path -LiteralPath $pair[0] -PathType Leaf)) { "consumers: missing artifact $($pair[0])" }
        elseif ((Get-FileHash -LiteralPath $pair[0]).Hash -cne $pair[1]) { "consumers: $id export differs from its receipt" }
    }
}
