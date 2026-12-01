#!/usr/bin/env bash
# Install an extracted portable release for the current Linux user.
set -euo pipefail
export LC_ALL=C
case "${1:-}" in
    '') mode=install ;;
    --uninstall) mode=uninstall ;;
    *) echo 'Usage: ./install.sh [--uninstall]' >&2; exit 2 ;;
esac
(( $# <= 1 )) || { echo 'Usage: ./install.sh [--uninstall]' >&2; exit 2; }
die() { echo "Inkrail: $*" >&2; exit 1; }

[[ $HOME == /* && $HOME != *$'\n'* && $HOME != *$'\r'* ]] || die 'An absolute, single-line HOME is required.'
src=$(cd -- "$(dirname -- "$0")" && pwd -P)
data=${XDG_DATA_HOME:-}
[[ $data == /* ]] || data=$HOME/.local/share
lib=$HOME/.local/lib
dest=$lib/inkrail
bin=$HOME/.local/bin/inkrail
desktop=$data/applications/inkrail.desktop
icon=$data/icons/hicolor/512x512/apps/inkrail.png
icon_file=share/icons/hicolor/512x512/apps/inkrail.png
desktop_file=share/applications/inkrail.desktop
menu_file=.inkrail-portable.desktop
links=("$bin" "$desktop" "$icon")
targets=("$dest/inkrail" "$dest/$menu_file" "$dest/$icon_file")

# The directory descriptor serializes installs without creating a stale lock file.
mkdir -p -- "$lib"
exec 9<"$lib"
flock -x 9

exists() { [[ -e $1 || -L $1 ]]; }
owned_link() { [[ -L $1 && $(readlink -- "$1") == "$2" ]]; }
check_destination() {
    if exists "$dest"; then
        [[ -d $dest && ! -L $dest && -f $dest/$menu_file && -f $dest/files.sha256 ]] ||
            die "Refusing to replace an unmanaged path: $dest"
        # An explicit --data profile or other personal files could be inside the app.
        local extra
        extra=$(cd -- "$dest" && comm -23 \
            <(find . ! -type d -printf '%P\n' | sort) \
            <({ cut -c 67- files.sha256; printf '%s\n' "$menu_file" files.sha256; } | sort))
        [[ -z $extra ]] || die "Keep or move these additional files before removing the installed app: $extra"
    fi
}

if [[ $mode == uninstall ]]; then
    check_destination
    for i in "${!links[@]}"; do
        if owned_link "${links[i]}" "${targets[i]}"; then rm -- "${links[i]}"; fi
    done
    if [[ -d $dest ]]; then rm -r -- "$dest"; fi
    echo 'Removed the portable installation. Your letters and preferences are retained.'
    exit 0
fi

[[ -f $src/files.sha256 && -x $src/inkrail && -f $src/$desktop_file && -f $src/$icon_file ]] ||
    die 'Run install.sh from the complete extracted portable archive.'
check_destination
work=$(mktemp -d -- "$lib/.inkrail-install.XXXXXXXX")
stage=$work/bundle
mkdir -- "$stage"
cleanup() {
    # Restore the previous complete bundle if the final rename failed.
    if [[ -d $work/previous && ! -e $dest ]]; then mv -T -- "$work/previous" "$dest"; fi
    rm -r -- "$work"
}
trap cleanup EXIT

# Only copy files in the release manifest, even if the extracted folder contains
# letters or other files. Check the staged copy before touching an existing install.
(
    cd -- "$src"
    while IFS= read -r line; do
        [[ $line =~ ^[0-9a-f]{64}\ \ (.+)$ ]] || die 'Invalid release manifest.'
        name=${BASH_REMATCH[1]}
        [[ $name != /* && /$name/ != */../* && /$name/ != */./* && -f $name && ! -L $name ]] ||
            die "Invalid release file: $name"
        printf '%s\0' "$name"
    done < files.sha256 | xargs -0 -r cp -p --parents -t "$stage" --
    cp -- files.sha256 "$stage/"
)
(cd -- "$stage" && sha256sum --check --quiet files.sha256)
[[ -x $stage/inkrail && -x $stage/install.sh && -f $stage/$desktop_file && -f $stage/$icon_file ]] ||
    die 'The release manifest is missing application files.'

# Desktop Entry strings are unescaped before tokenizing the Exec command.
# Quote the single executable argument, then escape its backslashes for the entry.
exe=$dest/inkrail
exe=${exe//\\/\\\\}
exe=${exe//\"/\\\"}
exe=${exe//\$/\\\$}
exe=${exe//\`/\\\`}
exe=${exe//%/%%}
exe=${exe//\\/\\\\}
while IFS= read -r line; do
    if [[ $line == Exec=inkrail ]]; then printf 'Exec="%s"\n' "$exe"; else printf '%s\n' "$line"; fi
done < "$stage/$desktop_file" > "$stage/$menu_file"

# Recognize the two preview installers only by their known link target or by
# matching the stock launcher/icon. Never modify their bundles or profiles.
stock_preview_entry() {
    local path=$1 preview line
    for preview in "$HOME/.local/opt/inkrail" "$HOME/.local/share/inkrail"; do
        if [[ $path == "$bin" ]] && owned_link "$bin" "$preview/inkrail"; then return 0; fi
        if [[ $path == "$desktop" && ! -L $path && -f $path && -f $preview/$desktop_file ]]; then
            if cmp -s -- "$desktop" <(while IFS= read -r line; do
                if [[ $line == Exec=inkrail ]]; then printf 'Exec=%s/inkrail\n' "$preview"; else printf '%s\n' "$line"; fi
            done < "$preview/$desktop_file"); then return 0; fi
        fi
        if [[ $path == "$icon" && ! -L $path && -f $path && -f $preview/$icon_file ]] &&
            cmp -s -- "$path" "$preview/$icon_file"; then return 0; fi
    done
    return 1
}

for i in "${!links[@]}"; do
    path=${links[i]}
    if exists "$path" && ! owned_link "$path" "${targets[i]}" && ! stock_preview_entry "$path"; then
        die "An existing launcher or icon belongs to another installation: $path"
    fi
    mkdir -p -- "$(dirname -- "$path")"
done
if [[ -d $dest ]]; then mv -T -- "$dest" "$work/previous"; fi
mv -T -- "$stage" "$dest"
for i in "${!links[@]}"; do
    ln -sfT -- "${targets[i]}" "${links[i]}"
done
echo "Installed Inkrail. Open it from the application menu or run $bin."
