param($copy, $list)
Edit-File "$copy/game/runtime/addon-worker/src/main.rs" 'flag == "--check-addon"' 'flag == "--check-guest"'
Assert-Findings (Get-Findings $copy $list) 'consumers: startup path S3, --check-addon is gone from game/runtime/addon-worker/src/main.rs'
