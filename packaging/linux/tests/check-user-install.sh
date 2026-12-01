#!/usr/bin/env bash
# Check portable installation and removal in an isolated home directory on Linux.
set -euo pipefail
archive=$(realpath -- "${1:?Pass an Inkrail portable tar.gz}")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
tar -xzf "$archive" -C "$work"
src=$work/$(basename "$archive" .tar.gz)
test_home="$work/Home with space"
test_data="$work/desktop data"
as_test_user() { env HOME="$test_home" XDG_DATA_HOME="$test_data" "$@"; }
dest=$test_home/.local/lib/inkrail
bin=$test_home/.local/bin/inkrail
desktop=$test_data/applications/inkrail.desktop
icon_file=share/icons/hicolor/512x512/apps/inkrail.png
icon=$test_data/${icon_file#share/}
preview=$test_home/.local/share/inkrail
profiles=("$test_data/Inkrail" "$test_data/inkrail" "$preview" "$work/custom library")
for dir in "${profiles[@]}"; do
    mkdir -p "$dir/Library/Letters"
    printf 'my letter\n' > "$dir/Library/Letters/keep.json"
done
mkdir -p "$preview/share/applications" "$(dirname "$preview/$icon_file")" \
    "$(dirname "$bin")" "$(dirname "$desktop")" "$(dirname "$icon")"
# Model a preview where its application and default writing profile share a directory.
cp "$src/inkrail" "$preview/inkrail"
cp "$src/share/applications/inkrail.desktop" "$preview/share/applications/inkrail.desktop"
cp "$src/$icon_file" "$preview/$icon_file"
ln -s "$preview/inkrail" "$bin"
sed "s|^Exec=inkrail$|Exec=$preview/inkrail|" "$preview/share/applications/inkrail.desktop" > "$desktop"
cp "$src/$icon_file" "$icon"
echo 'personal file' > "$src/my-letter.txt"

as_test_user "$src/install.sh"
[[ $(readlink "$bin") == "$dest/inkrail" && -x $bin && -f $desktop && -f $icon ]]
[[ ! -e $dest/my-letter.txt ]]
(cd "$dest" && sha256sum --quiet --check files.sha256)
grep -Fxq "Exec=\"$dest/inkrail\"" "$desktop"
cmp -- "$icon" "$src/$icon_file"
if command -v desktop-file-validate >/dev/null; then desktop-file-validate "$desktop"; fi

# Exercise application-menu launching in a home path containing a space.
printf '#!/bin/sh\nprintf opened > "$INKRAIL_INSTALL_PROOF"\n' > "$dest/inkrail"
export INKRAIL_INSTALL_PROOF="$work/launched"
as_test_user gio launch "$desktop"
for ((i=0; i < 50; i++)); do
    [[ -f $INKRAIL_INSTALL_PROOF ]] && break
    sleep 0.1
done
[[ $(cat "$INKRAIL_INSTALL_PROOF") == opened ]]

# A release with a bad checksum must leave the installed version runnable.
cp "$src/START-HERE.txt" "$work/original"
echo damage >> "$src/START-HERE.txt"
if as_test_user "$src/install.sh"; then echo 'Installed a damaged release' >&2; exit 1; fi
"$bin"
mv "$work/original" "$src/START-HERE.txt"
as_test_user "$src/install.sh"
as_test_user "$dest/install.sh"
cmp -- "$bin" "$src/inkrail"

# Refuse to delete custom files even if someone selected the app directory as data.
mkdir -p "$dest/Library/Letters"
echo preserve > "$dest/Library/Letters/custom.json"
if as_test_user "$dest/install.sh" --uninstall; then echo 'Removed additional files' >&2; exit 1; fi
[[ -x $bin && $(cat "$dest/Library/Letters/custom.json") == preserve ]]
mv "$dest/Library" "$work/in-app-library"

# Replacing a registered path with a personal file protects it on uninstall.
rm -- "$desktop"
echo 'my launcher' > "$desktop"
as_test_user "$dest/install.sh" --uninstall
as_test_user "$src/install.sh" --uninstall
[[ ! -e $dest && ! -L $bin && ! -L $icon && $(cat "$desktop") == 'my launcher' ]]
if as_test_user "$src/install.sh"; then echo 'Overwrote a personal launcher' >&2; exit 1; fi
[[ ! -e $dest && ! -L $bin && $(cat "$desktop") == 'my launcher' ]]
for dir in "${profiles[@]}"; do
    [[ $(cat "$dir/Library/Letters/keep.json") == 'my letter' ]]
done
cmp -- "$preview/inkrail" "$src/inkrail"
echo 'Verified portable install, menu launch, upgrades, uninstall, and profile preservation.'
