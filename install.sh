#!/usr/bin/env bash
# Auto-install this dotfiles setup on Arch Linux.
#
# Usage:  ./install.sh
# Skips:  SKIP_APPS=1 SKIP_PLUGINS=1 SKIP_I3_BUILD=1 ./install.sh
#
# Safe to re-run: existing regular files are backed up as *.bak.<timestamp>
# before symlinks/copies replace them. No autologin is configured.
set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUDO=()
[[ ${EUID:-$(id -u)} -eq 0 ]] || SUDO=(sudo)

say()  { printf '\n\033[1;32m==>\033[0m %s\n' "$*"; }
ok()   { printf '    ok      %s\n' "$*"; }
warn() { printf '    [!]     %s\n' "$*" >&2; }
die()  { printf '\n\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

command -v pacman >/dev/null || die "This installer is for Arch Linux (pacman not found)."
if [[ ${#SUDO[@]} -gt 0 ]] && ! command -v sudo >/dev/null; then
    die "sudo is required. Run as root instead."
fi

stamp="$(date +%Y%m%d%H%M%S)"

backup() {
    local dst="$1"
    if [[ -e "$dst" && ! -L "$dst" ]]; then
        mv "$dst" "${dst}.bak.${stamp}"
    fi
}

link() {
    local src="$1" dst="$2"
    mkdir -p "$(dirname "$dst")"
    if [[ -L "$dst" && "$(readlink -f "$dst")" == "$src" ]]; then
        return 0
    fi
    backup "$dst"
    ln -sfn "$src" "$dst"
    ok "$dst -> $src"
}

# Copy while replacing the original home (/home/zer) with the current $HOME.
copy_subst() {
    local src="$1" dst="$2"
    mkdir -p "$(dirname "$dst")"
    backup "$dst"
    sed "s|/home/zer|${HOME}|g" "$src" > "$dst"
    ok "$dst (paths rewritten for $HOME)"
}

read_packages() {
    grep -vE '^[[:space:]]*(#|$)' "$1" | tr -d '\r'
}

# ---------------------------------------------------------------- packages --
say "Installing packages"
mapfile -t PKGS < <(read_packages "$REPO/packages.txt")
if [[ ${SKIP_APPS:-0} != 1 ]]; then
    mapfile -t APPS < <(read_packages "$REPO/packages-apps.txt")
    PKGS+=("${APPS[@]}")
fi
"${SUDO[@]}" pacman -S --needed --noconfirm "${PKGS[@]}"

# ------------------------------------------------------------ symlink tree --
say "Linking configs into $HOME"
link "$REPO/i3/config"                       "$HOME/.config/i3/config"
link "$REPO/i3/i3status/config"              "$HOME/.config/i3status/config"
link "$REPO/nvim"                            "$HOME/.config/nvim"
link "$REPO/alacritty/alacritty.toml"        "$HOME/.config/alacritty/alacritty.toml"

link "$REPO/config/Xresources"               "$HOME/.Xresources"
link "$REPO/config/gtkrc-2.0"                "$HOME/.gtkrc-2.0"
link "$REPO/config/dmrc"                     "$HOME/.dmrc"
link "$REPO/config/chromium-flags.conf"      "$HOME/.config/chromium-flags.conf"
link "$REPO/config/user-dirs.dirs"           "$HOME/.config/user-dirs.dirs"
link "$REPO/config/gtk-3.0/settings.ini"     "$HOME/.config/gtk-3.0/settings.ini"
link "$REPO/config/gtk-4.0/settings.ini"     "$HOME/.config/gtk-4.0/settings.ini"
link "$REPO/config/flameshot/flameshot.ini"  "$HOME/.config/flameshot/flameshot.ini"
link "$REPO/config/pcmanfm/default/pcmanfm.conf" "$HOME/.config/pcmanfm/default/pcmanfm.conf"
link "$REPO/config/environment.d/99-dota2-cursors.conf" "$HOME/.config/environment.d/99-dota2-cursors.conf"
link "$REPO/config/environment.d/50-terminal.conf"      "$HOME/.config/environment.d/50-terminal.conf"

copy_subst "$REPO/config/fehbg" "$HOME/.fehbg"
copy_subst "$REPO/config/pcmanfm/default/desktop-items-0.conf" \
           "$HOME/.config/pcmanfm/default/desktop-items-0.conf"
chmod +x "$HOME/.fehbg"

say "Linking shell files and helper scripts"
link "$REPO/shell/bashrc"        "$HOME/.bashrc"
link "$REPO/shell/bash_profile"  "$HOME/.bash_profile"
link "$REPO/shell/profile"       "$HOME/.profile"
for f in "$REPO"/scripts/*; do
    [[ -f "$f" ]] || continue
    link "$f" "$HOME/.local/bin/$(basename "$f")"
done
chmod +x "$HOME"/.local/bin/{mpris,show-desktop,pcmanfm-repaint-watch} 2>/dev/null || true

# ---------------------------------------------------------- wallpaper/icons --
say "Installing wallpaper and desktop icons"
install -Dm644 "$REPO/wallpapers/marci.jpg" "$HOME/wallpapers/marci.jpg"
ok "$HOME/wallpapers/marci.jpg"
for f in "$REPO"/desktop/*.desktop; do
    [[ -f "$f" ]] || continue
    install -Dm644 "$f" "$HOME/Desktop/$(basename "$f")"
done
ok "desktop entries copied ($(find "$REPO/desktop" -name '*.desktop' | wc -l) files)"

# ------------------------------------------------------------ cursor theme --
CURSOR_PACK="${CURSOR_PACK:-dota2-the-international-2015}"
say "Installing cursor theme '$CURSOR_PACK'"
mkdir -p "$HOME/.local/share/icons"
if curl -fsSL "https://github.com/0443n/dota2-cursors/releases/latest/download/${CURSOR_PACK}.tar.gz" \
    | tar xz -C "$HOME/.local/share/icons"; then
    ok "$HOME/.local/share/icons/$CURSOR_PACK"
else
    warn "could not download cursor theme (network?); set CURSOR_THEME manually"
fi

# ----------------------------------------------------------- system env --
say "Setting system environment variables"
ensure_env() {
    local key="$1" val="$2" file=/etc/environment
    if "${SUDO[@]}" grep -q "^${key}=" "$file" 2>/dev/null; then
        "${SUDO[@]}" sed -i "s|^${key}=.*|${key}=${val}|" "$file"
    else
        printf '%s=%s\n' "$key" "$val" | "${SUDO[@]}" tee -a "$file" >/dev/null
    fi
    ok "$key=$val in /etc/environment"
}
ensure_env TERMINAL alacritty
ensure_env GTK_THEME adw-gtk3-dark
ensure_env QT_QPA_PLATFORMTHEME gtk3

# -------------------------------------------------------------- custom i3 --
if [[ ${SKIP_I3_BUILD:-0} != 1 ]]; then
    say "Building custom i3 from github.com/zerokol-cmd/i3-desktop"
    bash "$REPO/i3-custom/build-i3.sh"
else
    warn "SKIP_I3_BUILD=1: using the package i3-wm binary (no _NET_WM_WINDOW_TYPE_DESKTOP support)"
fi

# ------------------------------------------------------------- nvim plugins --
if [[ ${SKIP_PLUGINS:-0} != 1 && -x "$(command -v nvim)" ]]; then
    say "Installing Neovim plugins via lazy.nvim (can take a minute)"
    nvim --headless "+Lazy! sync" +qa || warn "lazy.nvim sync failed; run :Lazy sync inside nvim"
fi

if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface color-scheme prefer-dark 2>/dev/null || true
fi

say "Done"
echo "Log out and back in (or reboot) so the new session environment takes effect."
echo "LightDM will show the i3 session; autologin is intentionally not configured."
