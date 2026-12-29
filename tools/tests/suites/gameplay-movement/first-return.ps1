$first = @{stopDiagnostics=@{verdict='client-local-disconnect';epoch=21;requestedTick=1860}}
$entry = @{peer=402;epoch=21;player=302;sequence=10}
$next = @{peer=403;epoch=22;player=302;sequence=25}
$actor = @{peer=401;epoch=11;player=301;sequence=1}
$retired = @{peer=402;epoch=21;player=302;tick=1862;sequence=15;reason='unknown'}
$take = $actor.Clone(); $take.sequence=17; $take.tick=2020; $take.targetTick=2020; $take.action='take'; $take.afterOwner=301
$move = $actor.Clone(); $move.sequence=19; $move.tick=2040; $move.targetTick=2040; $move.action='right'; $move.beforeXMm=110; $move.afterXMm=120
$take.beforeOwner=$null
$take.bodyId=9
$take.inputSequence=31
$move.bodyId=9
$move.inputSequence=32
$move.requestId=83
