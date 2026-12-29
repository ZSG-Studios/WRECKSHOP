param([string] $name)

# `blank` comes from the current folder. The embedded packages must not replace it.
$empty = [IO.Directory]::CreateDirectory("$Work/$name").FullName
Assert-Refused '--catalog', 'blank' 'missing folder experiences' $empty
'catalog-blank-elsewhere'
