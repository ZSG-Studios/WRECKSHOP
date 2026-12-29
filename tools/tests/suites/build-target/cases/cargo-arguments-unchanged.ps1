param($copy)
# A start without settings gets its own arguments and nothing else.
Edit-CargoStart $copy 'got $(($Arguments | ForEach-Object { ''['' + $_ + '']'' }) -join '''')'
[void](Add-Toolchain $copy)
Assert-Findings (Get-CargoAnswers $copy 'tree --locked') 'got [tree][--locked]'
