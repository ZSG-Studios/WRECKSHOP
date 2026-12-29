# Retain the full wait, update end and fixed boundaries while moving receive.
$updates[1].receiveEndOffsetNs = $hold.resumedNs - $updates[1].startNs - 1
Refuse 'resume after receive completed' 'hold resumes after receive completed' {
    Confirm-H11RoleWindow $updates $authority $client $updateHeader $control $solveContexts
}
