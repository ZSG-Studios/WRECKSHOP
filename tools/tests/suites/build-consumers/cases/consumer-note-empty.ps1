param($copy, $list)
(Get-Row $list.Consumers 'xmake.lua').Note = ''
Assert-Findings (Get-Findings $copy $list) 'consumers: no disposition for xmake.lua'
