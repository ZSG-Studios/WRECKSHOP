# Passive functions only. A caller supplies a fresh queue view and reviewed facts.
function Get-HandoffPin([string]$Text) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))
}

function Get-HandoffView([string]$Queue, [int]$Stage = 1,
    [string]$Roster = '', [string[]]$OwnerFacts = @(), [string[]]$ReleaseFacts = @()) {
    $part = ''
    $sections = $reservations = $assignments = 0
    $workflow = [Collections.Generic.List[string]]::new()
    $products = @{}
    $inside = $false
    $currentStage = $null
    foreach ($line in ($Queue -split '\r?\n')) {
        if ($line -cmatch '^## ') {
            if ($null -eq $currentStage -and $line -cmatch '^## Stage ([0-9]+)(?: · |$)') {
                $currentStage = [int]$Matches[1]
            }
            $inside = $line -cmatch "^## Stage $Stage(?: · |$)"
            if ($inside) { $sections++ }
            $part = ''
        }
        if (!$inside) { continue }
        if ($line -cmatch '^### ') {
            $part = ''
            if ($line -ceq "### Stage $Stage workflow reservations") { $reservations++; $part = 'workflow' }
            if ($line -ceq "### Stage $Stage assignments") { $assignments++; $part = 'product' }
            continue
        }
        if (!$line.Trim()) { continue }
        if ($part -eq 'workflow') { $workflow.Add($line) }
        if ($part -eq 'product' -and $line -cmatch '^(\d{4}-\d\d-\d\d \d\d:\d\d(?::\d\d)?) UTC · (S\d+-[A-Z0-9-]+) · (.+)$') {
            $id = $Matches[2]
            $body = $Matches[3]
            $stamp = $Matches[1]
            if (!$id.StartsWith("S$Stage-")) { continue }
            if ($products.ContainsKey($id)) { $products[$id] = $null; continue }
            $time = [datetime]::MinValue
            $valid = [datetime]::TryParseExact($stamp,[string[]]@('yyyy-MM-dd HH:mm','yyyy-MM-dd HH:mm:ss'),
                [cultureinfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$time)
            $products[$id] = if ($valid -and $body -cmatch '^(.+?) READY\. ') {
                @{ Owner = $Matches[1]; Pin = Get-HandoffPin $line }
            }
        }
    }
    # Undated reservation clocks are opaque. A row's position never establishes authority.
    @{
        Valid = ($sections -eq 1 -and $reservations -eq 1 -and $assignments -eq 1)
        Workflow = Get-HandoffPin ($workflow -join [char]10)
        # Stable facts only. Exclude poll times, incidental activity and narration.
        Routing = Get-HandoffPin (ConvertTo-Json -Compress -InputObject @(
            (Get-HandoffPin $Roster)
            (@($OwnerFacts | Sort-Object -CaseSensitive) -join [char]10)
            (@($ReleaseFacts | Sort-Object -CaseSensitive) -join [char]10)
        ))
        Stage = $Stage
        CurrentStage = $currentStage
        WorkflowRows = $workflow.ToArray()
        Products = $products
    }
}

function Compare-HandoffView([hashtable]$Previous,[hashtable]$Current) {
    # A hint for callers parsing a changed queue. Evidence updates bypass this filter.
    if (!$Previous.Valid -or !$Current.Valid -or $Previous.Stage -ne $Current.Stage -or
        $Previous.CurrentStage -ne $Current.CurrentStage) {
        return @{ Reconcile=$true; WorkflowChanged=$true; Tasks=@(); Rebalance=$true }
    }
    $ids=[Collections.Generic.HashSet[string]]::new([string[]]$Previous.Products.Keys)
    $ids.UnionWith([string[]]$Current.Products.Keys)
    $changed=foreach ($id in $ids) {
        $before=$Previous.Products[$id]
        $after=$Current.Products[$id]
        # A duplicate or unready assignment has a key with a null value. Absence is a separate state.
        if ($null -eq $before -and $null -eq $after -and
            $Previous.Products.ContainsKey($id) -and $Current.Products.ContainsKey($id)) { continue }
        if (!$before -or !$after -or $before.Pin -cne $after.Pin) { $id }
    }
    $workflowChanged = $Previous.Workflow -cne $Current.Workflow
    @{ Reconcile=$false; WorkflowChanged=$workflowChanged; Tasks=@($changed)
       Rebalance=($workflowChanged -or @($changed).Count -gt 0 -or
           !$Previous.Routing -or $Previous.Routing -cne $Current.Routing) }
}

# Only reviewed, ready, disjoint work. Never writes a claim or starts a chat.
function Get-ParallelWorkPlan([object[]]$Work, [string[]]$AvailableOwners) {
    $choices = @{}
    $byOwner = @{}
    foreach ($row in $Work) {
        $key = ([string]$row.Id).Trim()
        if (!$key -or $choices.ContainsKey($key)) { throw 'Missing or duplicate work ID' }
        $choices[$key] = @($row.EligibleOwners | Where-Object {
            $_ -is [string] -and ![string]::IsNullOrWhiteSpace($_) -and $_ -in $AvailableOwners
        } | Select-Object -Unique)
    }
    # Reassign tentative matches only if the displaced bundle also gets a worker.
    function Find-FreeOwner([string]$Bundle, [hashtable]$Visited) {
        foreach ($candidate in $choices[$Bundle]) {
            if ($Visited.ContainsKey($candidate)) { continue }
            $Visited[$candidate] = $true
            if (!$byOwner.ContainsKey($candidate) -or
                (Find-FreeOwner $byOwner[$candidate] $Visited)) {
                $byOwner[$candidate] = $Bundle
                return $true
            }
        }
        return $false
    }
    $unmatched = foreach ($key in ($choices.Keys | Sort-Object { $choices[$_].Count }, { $_ })) {
        if (!(Find-FreeOwner $key @{})) { $key }
    }
    @{ ByOwner = $byOwner; Unmatched = @($unmatched) }
}

function Resolve-QueueHandoff {
    param([hashtable]$View, [hashtable]$Event, [Collections.Generic.HashSet[string]]$Seen)
    $old = $Event.Original
    $new = $Event.Successor
    $wait = $Event.Waiter
    $auth = $Event.Authority
    $review = $Event.Review
    $key = $null
    $reason = do {
        if ($null -eq $Seen -or ![object]::Equals($View.Valid,$true)) { 'incomplete-view'; break }
        if ($Event.Control -cne 'allowed' -or $Event.Control -isnot [string]) { 'stop'; break }
        if ($Event.Claim -cne 'free' -or $Event.Claim -isnot [string]) { 'claimed-or-unknown'; break }
        if ($wait.State -cne 'waiting' -or $wait.State -isnot [string]) { 'owner-not-waiting'; break }
        if (!$old -or !$new -or !$wait -or !$auth -or !$review) { 'missing-evidence'; break }
        $invalid = $false
        foreach ($item in $old,$new,$wait) {
            if ($item.Id -isnot [string] -or $item.Id -cnotmatch '^S\d+-[A-Z0-9-]+$') { $invalid = $true; break }
            $row = $View.Products[$item.Id]
            if (!$row -or $item.Owner -isnot [string] -or $item.Owner -cne $row.Owner -or
                $item.Assignment -isnot [string] -or $item.Assignment -cne $row.Pin) { $invalid = $true; break }
        }
        if ($invalid) { 'assignment-or-owner'; break }
        if ($old.State -cne 'held-before-command' -or $old.State -isnot [string] -or
            ($old.Invoked -isnot [int] -and $old.Invoked -isnot [long]) -or $old.Invoked -ne 0 -or
            $old.Failure -isnot [string] -or $old.Failure -cnotmatch '^[0-9A-F]{64}$') { 'retain-failure'; break }
        if ($old.Id -ceq $new.Id -or $old.Owner -cne $new.Owner -or $wait.Id -in $old.Id,$new.Id -or
            ![object]::Equals($old.Id,$wait.On) -or ![object]::Equals('MAIN',$auth.By) -or
            ![object]::Equals($old.Id,$auth.From) -or ![object]::Equals($new.Id,$auth.To) -or
            ![object]::Equals($wait.Id,$auth.For) -or ![object]::Equals($new.Assignment,$auth.Assignment) -or
            ![object]::Equals($old.Assignment,$auth.OriginalAssignment) -or ![object]::Equals($wait.Assignment,$auth.WaiterAssignment) -or
            ![object]::Equals($View.Workflow,$auth.Workflow) -or ![object]::Equals($auth.Explicit,$true)) { 'authority'; break }
        # Scope pin covers revision, frozen files, role/target, image, exact cases and command.
        if ($old.Scope -isnot [string] -or $old.Scope -cnotmatch '^[0-9A-F]{64}$' -or
            ![object]::Equals($old.Scope,$new.Scope) -or ![object]::Equals($old.Scope,$auth.Scope) -or
            ![object]::Equals($old.Scope,$wait.Expected) -or ![object]::Equals($old.Scope,$review.Scope) -or
            $wait.Inputs -isnot [string] -or $wait.Inputs -cnotmatch '^[0-9A-F]{64}$' -or
            ![object]::Equals($wait.Inputs,$auth.WaiterInputs)) { 'scope'; break }
        foreach ($item in $old,$new,$wait) {
            if ($item.Delivery -isnot [string] -or !$item.Delivery.Trim() -or
                ![object]::Equals($item.Delivery,$item.Pickup) -or ![object]::Equals('once',$item.DeliveryState)) { $invalid = $true; break }
        }
        if ($invalid) { 'pickup-or-duplicate'; break }
        if ($old.Delivery -ceq $new.Delivery -or $wait.Delivery -in $old.Delivery,$new.Delivery) { 'pickup-or-duplicate'; break }
        if (![object]::Equals('passed-released',$new.State) -or $new.Receipt -isnot [string] -or
            $new.Receipt -cnotmatch '^[0-9A-F]{64}$' -or ![object]::Equals($new.Exact,$true)) { 'no-positive-release'; break }
        if (![object]::Equals('MAIN',$review.By) -or ![object]::Equals($new.Id,$review.Task) -or
            ![object]::Equals($new.Receipt,$review.Receipt) -or ![object]::Equals($old.Failure,$review.Failure) -or
            ![object]::Equals($review.Verified,$true)) { 'unreviewed'; break }
        if ($Event.OtherGates -cne 'verified' -or $Event.OtherGates -isnot [string]) { 'other-prerequisites'; break }
        # Dedupe by the existing work, independent of queue order, receipt reformatting or delivery retry.
        $key = Get-HandoffPin (@($wait.Id,$wait.Owner,$wait.Inputs,$old.Id,$old.Scope) -join [char]10)
        if ($Seen.Contains($key)) { 'already-reviewed'; break }
        'recheck-existing-owner'
    } while ($false)
    [pscustomobject]@{ Reason=$reason; Key=$key; Owner=$wait.Owner; Task=$wait.Id; Failure=$old.Failure }
}

# Advisory only. Supply a current Get-HandoffView and independently reconciled owner evidence.
function Find-HandoffSourceRelease {
    param([hashtable]$View, [int]$Stage, [string]$Generation, [string]$Producer, [hashtable]$Evidence)
    $answer = [pscustomobject]@{
        State = 'reconcile'; Reason = 'section'; Row = $null; Pin = $null
        Producer = $Producer; ProductVerdict = 'unknown'
    }
    if (!$View.Valid -or $Stage -lt 1 -or $Stage -ne $View.Stage -or $View.CurrentStage -ne $Stage -or
        $Generation -cnotmatch '\A[A-Z]+[1-9][0-9]*\z' -or $Producer -cnotmatch "\AS$Stage-[A-Z]+[0-9]+\z" -or
        !$View.WorkflowRows -or (Get-HandoffPin ($View.WorkflowRows -join [char]10)) -cne $View.Workflow) {
        return $answer
    }
    # Only a top-level MAIN declaration counts. Never scan a display copy or assignment body.
    $header = '^(?:(?:[0-9]{4}-[0-9]{2}-[0-9]{2} )?[0-9]{2}:[0-9]{2}(?::[0-9]{2})? UTC (?:· )?)?MAIN ' + $Generation + ' SOURCE '
    $rows = @($View.WorkflowRows -cmatch $header)
    if (!$rows.Count) { $answer.Reason = 'missing'; return $answer }
    if ($rows.Count -ne 1 -or $rows[0] -cnotmatch ($header + 'RELEASED(?:\.| ·|$)')) {
        $answer.Reason = 'ambiguous-or-held'; return $answer
    }
    $answer.Row = $rows[0]
    $answer.Pin = Get-HandoffPin $answer.Row
    $answer.Reason = 'terminal-evidence'
    if (!$Evidence -or $Evidence.Stage -ne $Stage -or $Evidence.Generation -cne $Generation -or
        $Evidence.Producer -cne $Producer -or ![object]::Equals($answer.Pin,$Evidence.RowPin) -or
        $Evidence.RecordPin -isnot [string] -or $Evidence.RecordPin -cnotmatch '\A[0-9A-F]{64}\z' -or
        ![object]::Equals($Evidence.Terminal,$true) -or ![object]::Equals($Evidence.Released,$true) -or
        ![object]::Equals($Evidence.LastConsumer,$true) -or
        $answer.Row -cnotmatch ($header + 'RELEASED(?:\.| ·) (?:actual last consumer )?(?:S' +
            $Stage + '-)?' + $Producer.Split('-')[1] + ' (?:terminal|launcher)\b')) {
        return $answer
    }
    if ($Evidence.ProductVerdict -isnot [string] -or $Evidence.ProductVerdict -cnotin 'failed','passed' -or
        ($Evidence.LauncherExit -isnot [int] -and $Evidence.LauncherExit -isnot [long]) -or
        ($Evidence.LauncherExit -ne 0 -and $Evidence.ProductVerdict -ceq 'passed')) { return $answer }
    if ($answer.Row -cmatch '\brc=(-?[0-9]+)\b' -and "$($Evidence.LauncherExit)" -cne $Matches[1]) { return $answer }
    $answer.ProductVerdict = $Evidence.ProductVerdict
    $answer.State = 'release-recorded'
    $answer.Reason = 'matched'
    $answer
}
