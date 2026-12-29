#Requires -Version 7.2
# Definitions only. Every case builds a fresh fixture in its own script scope.
. "$PSScriptRoot/adapter.ps1"
. "$PSScriptRoot/witness.ps1"

function New-Witness {
    $poses = @{60=-90;61=-80;62=-70;63=-60;80=-70;81=-80;82=-90;100=-80;101=-70;102=-60;103=-50}
    $x = -100
    $authority = foreach ($offset in 59..110) {
        if ($poses.ContainsKey($offset)) { $x = $poses[$offset] }
        $edge = switch ($offset) { 63 {'begin'} 82 {'exit'} 102 {'begin'} default {'none'} }
        $hits = if ($offset -ge 102){2}elseif($offset -ge 63){1}else{0}
        @{Tick=[long](300+$offset);BodyId='fixture';Owner='A:1';Xmm=$x;Ymm=0;Zmm=0;Hits=$hits
          Inside=($offset -in 63..81 -or $offset -ge 102);Edge=$edge;EdgeRef="edge-$offset"}
    }
    $cues = foreach ($role in 'Host','A:1','B:1') {
        @{Role=$role;Id='new-cue';SourceRef="cue-$role";BodyId='fixture';BeginRef='edge-102';CommittedTick=403L}
    }
    @{
        AnchorTick=300L;BodyId='fixture';Authority=$authority;Cues=$cues
        Evidence=@{DeniedReadRef='denial-source';RestoredReadRef='restoration-source';CueCoverageRef='complete-streams';
                   DeniedBeginRef='edge-63';RestoredBeginRef='edge-102'}
    }
}
