param($copy)
Assert-Findings (Get-GraphFindings 'winit v0.30.13', 'windows_x86_64_gnu v0.52.6') @(
    'graph: windows_x86_64_gnullvm is not resolved', 'graph: windows_x86_64_gnu')
