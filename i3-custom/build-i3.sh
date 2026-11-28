#!/usr/bin/env bash
# Build and install the custom i3 WM used by this dotfiles setup.
#
# Fork:   https://github.com/zerokol-cmd/i3-desktop  (branch: next)
# Upstream: https://github.com/i3/i3
# Commit this setup was built from: 10aa125a (4.25-31-g10aa125a)
#
# The fork adds support for _NET_WM_WINDOW_TYPE_DESKTOP: desktop-type windows
# (e.g. the PCManFM desktop) are left unmanaged, mapped as-is and stacked at
# the bottom instead of becoming normal tiled windows.
#
# Usage: ./i3-custom/build-i3.sh
# Env:   I3_SRC=/path/to/i3  I3_REPO=<git-url>  SKIP_I3_BUILD=1
set -Eeuo pipefail

I3_SRC="${I3_SRC:-$HOME/git/i3}"
I3_REPO="${I3_REPO:-https://github.com/zerokol-cmd/i3-desktop.git}"
SUDO=()
[[ ${EUID:-$(id -u)} -eq 0 ]] || SUDO=(sudo)

say()  { printf '\n\033[1;32m==>\033[0m %s\n' "$*"; }
die()  { printf '\n\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

command -v git   >/dev/null || die "git is required"
command -v meson >/dev/null || die "meson is required (pacman -S meson)"
command -v ninja >/dev/null || die "ninja is required (pacman -S ninja)"

say "Custom i3 source: $I3_SRC"
if [[ -d "$I3_SRC/.git" ]]; then
    echo "Existing checkout found; using it as-is."
else
    mkdir -p "$(dirname "$I3_SRC")"
    git clone --branch next "$I3_REPO" "$I3_SRC"
fi

if ! git -C "$I3_SRC" remote get-url origin 2>/dev/null | grep -q 'zerokol-cmd/i3-desktop'; then
    echo "WARNING: origin is not the expected fork; check $I3_SRC" >&2
fi

say "Configuring meson build (--prefix=/usr)"
if [[ -f "$I3_SRC/build/build.ninja" ]]; then
    meson setup --reconfigure "$I3_SRC/build" "$I3_SRC" --prefix=/usr
else
    meson setup "$I3_SRC/build" "$I3_SRC" --prefix=/usr --wrap-mode=nodownload
fi

say "Compiling"
ninja -C "$I3_SRC/build"

say "Installing (sudo ninja -C build install)"
"${SUDO[@]}" ninja -C "$I3_SRC/build" install

say "Installed i3:"
i3 --version || true
echo
echo "Note: this overwrites the /usr/bin/i3* files provided by the i3-wm package."
echo "To return to the stock Arch build: sudo pacman -S --overwrite '*' i3-wm"
