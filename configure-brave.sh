#!/bin/bash
set -eu
cd "$(dirname "$0")"
dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
file="$dir/brave-browser.desktop"
backup="$file.before-ipu6"
if [[ ${1:-} == --restore ]]; then
    if [[ -f "$backup" ]]; then
        mv "$backup" "$file"
        rm -f "$HOME/.local/bin/ipu6-brave"
    fi
    exit 0
fi
command -v bwrap >/dev/null
mkdir -p "$dir" "$HOME/.local/bin"
[[ -f "$file" ]] || cp /usr/share/applications/brave-browser.desktop "$file"
[[ -f "$backup" ]] || cp "$file" "$backup"
grep -q '^Exec=/usr/bin/brave-browser-stable' "$backup"
install -m 755 bin/ipu6-brave "$HOME/.local/bin/ipu6-brave"
flag=--enable-features=WebRtcPipeWireCamera
grep -q WebRtcPipeWireCamera "$backup" && flag=
sed "s|^Exec=/usr/bin/brave-browser-stable|Exec=\"$HOME/.local/bin/ipu6-brave\" $flag|" "$backup" > "$file"
