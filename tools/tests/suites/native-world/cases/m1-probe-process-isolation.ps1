$probe = Get-WorldProbe '0A-P4' 4 'descending'
$Receipt.modules = $probe.Modules
New-WorldOutcome '0A-M1' (Test-ProbeProcess $probeFile $probe)
