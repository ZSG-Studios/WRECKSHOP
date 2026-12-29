param($copy, $list)
Edit-File "$copy/tools/addons/scripts.ps1" ',--export=wreck_load' ''
Assert-Findings (Get-Findings $copy $list) 'consumers: script runtime export flags is gone from tools/addons/scripts.ps1'
