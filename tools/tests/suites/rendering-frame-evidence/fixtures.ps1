function Expect-FrameRefusal([string] $Case, [string] $Reason, [scriptblock] $Action) {
    $observed = try { $null = & $Action; '' } catch { $_.Exception.Message }
    if (!$observed.Contains($Reason)) { throw "$Case unexpected frame result [$observed]" }
    "PASS frame $Case"
}

$sceneLine = 'client_render_extraction bevy_frame=125 screen=Movement epoch=Some(7) confirmed_tick=Some(94) owner=None cue_id=Some(4) viewport=Some([800, 600]) camera_m=Some([0.0, 7.0, 10.0]) camera_xyzw=Some([0.0, 0.0, 0.0, 1.0]) visible_body_m=Some([0.01, 0.0, 0.0]) visible_sensor_cue=true ui_mode=true ui_controls=true ui_tick=true ui_owner=true ui_cue=true visible_floor=true pf1_frame=Some(108) pf1_status=queued'
$scene = ConvertFrom-LiveFrameLine $sceneLine 10
$imageLine = 'client_frame_readback kind=contact screen=Movement bevy_frame=125 confirmed_tick=Some(94) cue_id=Some(4) width=800 height=600 path="contact.png"'
$image = ConvertFrom-LiveFrameLine $imageLine 30
$stall = @{bevyFrame=125;pf1Frame=108;stdoutLines=@{readback=30}}
$end = @{line=12}
$done = @{bevy_frame='125';pf1_frame='108';line=13}
$attempts = @(@{first=@{bevyFrame=127;pf1Frame=110;stdoutLines=@{request=14}}})
$requestLine = 'client_frame_readback_request kind=contact attempt=1 screen=Movement bevy_frame=125'
$request = ConvertFrom-LiveFrameLine $requestLine 9

function New-ReadbackLog([switch] $Duplicate) {
    . "$PSScriptRoot/../../suite-runner.ps1"
    $root = New-VerificationRun -Area testing
    $path = Join-Path $root 'frames/contact.png'
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $path))
    # Opaque bytes exercise only the launcher index and file digest. PNG decoding
    # and visual inspection belong to the retained-frame review.
    [IO.File]::WriteAllBytes($path, [byte[]](1, 2, 3))
    $lines = @(
        $sceneLine.Replace('bevy_frame=125','bevy_frame=124')
        $requestLine
        $sceneLine
        if ($Duplicate) { $sceneLine }
        $imageLine.Replace('"contact.png"', (ConvertTo-Json -InputObject $path -Compress))
    )
    [IO.File]::WriteAllLines((Join-Path $root 'client.log'), [string[]]$lines)
    @{
        Context = @{ paths = @{ testing=$root; logs=$root } }
        Child = @{ record = @{ frameDirectory='frames'; log='client.log' } }
    }
}
