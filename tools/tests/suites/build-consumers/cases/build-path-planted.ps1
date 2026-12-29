param($copy, $list)
$latin = [Text.Encoding]::Latin1
foreach ($planted in 'D:\work\repo\src\driver.c', 'c:/work/driver.c', 'C:\driver.c',
    '\\buildhost\share\driver.c', '/home/builder/src/driver.c', '/Users/builder/src/driver.c',
    '/mnt/d/work/driver.c', '/c/Users/builder/driver.c', '/root/src/driver.c', 'D:\\work\\repo\\driver.c',
    '\\?\UNC\buildhost\share\driver.c') {
    $expected = "consumers: bad holds a build path $planted"
    Assert-Findings (Test-BuildPaths 'bad' $latin.GetBytes("`0asm`0`0$planted`0")) $expected
    # The same path as UTF-16, starting at an odd byte.
    $wide = [byte[]](@(1) + [Text.Encoding]::Unicode.GetBytes("`0$planted`0"))
    Assert-Findings (Test-BuildPaths 'bad' $wide) $expected
}
# A mapped source name, a relative path, a web address and these few chance bytes are not build paths.
foreach ($clean in 'mono/src/driver.c', '/_/src/Program.cs', 'https://example.com/home/page/', 'R:\Sg|p5rL') {
    Assert-Findings (Test-BuildPaths 'ok' $latin.GetBytes("`0$clean`0")) @()
}
