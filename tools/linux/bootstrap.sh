#!/bin/sh
# First setup from the TC2 archive cache. The Fedora host supplies POSIX tools.
set -eu

if [ "$(/usr/bin/uname -s -m)" != 'Linux x86_64' ]; then
    printf '%s\n' 'Linux x86-64 is required.' >&2
    exit 1
fi

cd -P -- "$(/usr/bin/dirname -- "$0")/../.."
root=$(pwd -P)
data="$root/.data/linux"
archive="$data/cache/downloads/powershell-7.6.0-linux-x64.tar.gz"
# Matches tools/linux/toolchain.psd1 and the PowerShell release asset.
digest=04517472cf57d7f9cbd93897da9bed467c73ca6063c29d7655ebc20aa1d6023f

if [ ! -f "$archive" ]; then
    printf '%s\n' "Missing offline archive: $archive" >&2
    exit 1
fi
if ! printf '%s  %s\n' "$digest" "$archive" | /usr/bin/sha256sum --check --status; then
    printf '%s\n' "PowerShell archive checksum differs: $archive" >&2
    exit 1
fi

# An existing directory means an earlier attempt must be reconciled first.
bootstrap="$data/bootstrap"
/usr/bin/mkdir -- "$bootstrap"
/usr/bin/tar --extract --gzip --file "$archive" --directory "$bootstrap"
/usr/bin/chmod u+x -- "$bootstrap/pwsh"
exec "$bootstrap/pwsh" -NoLogo -NoProfile -NonInteractive -File "$root/tools/linux/setup.ps1" setup
