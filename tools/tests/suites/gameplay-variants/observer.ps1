$old = @{identity=31}
$new = @{identity=32;attempt=2}
$frame = @{Process=32;Attempt=2;EvidenceId='replacement-frame-42-line-5';Frame=42;Epoch=702
    BaselineTick=809;Tick=809;BaselineLine=2;ExtractionLine=4;ReadbackLine=5}
$joined = $frame + @{Order=1;Kind='FrameJoined';At=100L}
$live = @{Order=2;Kind='OriginalLive';At=101L;Process=31;HasExited=$false}
$exit = @{Order=1;Kind='OriginalExited';At=98L;Process=31;HasExited=$true}
$start = @{Order=2;Kind='ReplacementStarting';At=99L;Process=31}
$last = $joined.Clone()
$last.Order = 3
