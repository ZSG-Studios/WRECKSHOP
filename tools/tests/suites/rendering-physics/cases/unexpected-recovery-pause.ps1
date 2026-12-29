$updates[3].driver.paused=$true
Refuse 'unexpected pause during recovery' 'mode or pause differs' {Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts}
