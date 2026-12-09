#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════
#  yuno-liquid-glass — one-shot installer
#
#  One line (piped):
#    curl -fsSL https://raw.githubusercontent.com/YOUR_USERNAME/yuno-liquid-glass/main/install.sh | bash
#
#  Or locally:
#    bash install.sh [--with-hyprland] [--source] [--no-backup] [--uninstall] [-h]
# ═══════════════════════════════════════════════════════════════════

set -euo pipefail

REPO="${REPO_URL:-https://github.com/YOUR_USERNAME/yuno-liquid-glass.git}"
BRANCH="${REPO_BRANCH:-main}"

QS_DST="$HOME/.config/quickshell/yuno"
HYPR_DST="$HOME/.config/hypr"
CONF_NAME="yuno-rice.conf"
CONF_DST="$HYPR_DST/$CONF_NAME"
HLCONF_NAME="hyprland.conf"
HLCONF_DST="$HYPR_DST/$HLCONF_NAME"

WITH_HYPRCONF=0
DO_SOURCE=0
NO_BACKUP=0
UNINSTALL=0

c_pink=$'\033[38;5;218m'
c_crim=$'\033[38;5;131m'
c_b=$'\033[1m'
c_dim=$'\033[2m'
c_r=$'\033[0m'

say()  { printf '%s\n' "${c_pink}::${c_r} $*"; }
warn() { printf '%s\n' "${c_crim}!!${c_r} $*" >&2; }
die()  { warn "$*"; exit 1; }

print_help() {
    cat <<'HELP'
yuno-liquid-glass installer

Usage:
  curl -fsSL https://raw.githubusercontent.com/YOUR_USERNAME/yuno-liquid-glass/main/install.sh | bash
  bash install.sh [flags]

Flags:
  --with-hyprland  also install the packaged hyprland.conf
                   (replaces yours - a timestamped backup is made)
  --source         append 'source = ~/.config/hypr/yuno-rice.conf' to
                   hyprland.conf if it is not already sourcing the rice
  --no-backup      do not create timestamped backups
  --uninstall      remove the shell config and the rice conf
  -h, --help       show this help

Env:
  REPO_URL      override repo (default: https://github.com/YOUR_USERNAME/yuno-liquid-glass.git)
  REPO_BRANCH   override branch (default: main)
HELP
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --with-hyprland) WITH_HYPRCONF=1 ;;
        --source)        DO_SOURCE=1 ;;
        --no-backup)     NO_BACKUP=1 ;;
        --uninstall)     UNINSTALL=1 ;;
        -h|--help)       print_help; exit 0 ;;
        *)               die "unknown flag: $1 (try --help)" ;;
    esac
    shift
done

# ── uninstall ──────────────────────────────────────────────────────
if (( UNINSTALL )); then
    say "removing yuno-liquid-glass..."
    pkill -f "qs -p $HOME/.config/quickshell/yuno/shell.qml" 2>/dev/null || true
    pkill -f "quickshell -p $HOME/.config/quickshell/yuno/shell.qml" 2>/dev/null || true
    if [[ -d "$QS_DST" ]]; then
        rm -rf "$QS_DST"
        say "removed ${QS_DST}"
    fi
    if [[ -f "$CONF_DST" ]]; then
        rm -f "$CONF_DST"
        say "removed ${CONF_DST}"
    fi
    if [[ -f "$HLCONF_DST" && -f "${HLCONF_DST}.bak" ]]; then
        mv "$HLCONF_DST" "${HLCONF_DST}.pre-yuno"
        mv "${HLCONF_DST}.bak" "$HLCONF_DST"
        say "restored previous hyprland.conf from backup"
    fi
    say "done. other *.bak.* files remain in ~/.config"
    exit 0
fi

# ── locate sources (local checkout or fresh clone) ─────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)" || SCRIPT_DIR=""
SRC=""
MODE="local"

if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/config/quickshell/yuno/shell.qml" ]]; then
    SRC="$SCRIPT_DIR"
else
    MODE="remote"
    command -v git >/dev/null 2>&1 || die "git is required for the one-line install"
    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    say "fetching ${c_b}${REPO}${c_r} (branch: ${BRANCH})"
    if ! git clone --depth 1 --branch "$BRANCH" "$REPO" "$TMP/yuno-liquid-glass" 1>&2; then
        die "clone failed. set REPO_URL: curl -fsSL <url> | REPO_URL=https://github.com/you/yuno-liquid-glass.git bash"
    fi
    SRC="$TMP/yuno-liquid-glass"
fi

QS_SRC="$SRC/config/quickshell/yuno"
HYPR_SRC="$SRC/config/hypr"

[[ -f "$QS_SRC/shell.qml" ]]   || die "malformed repo: $QS_SRC/shell.qml missing"
[[ -f "$HYPR_SRC/$CONF_NAME" ]] || die "malformed repo: $HYPR_SRC/$CONF_NAME missing"

# ── dependency check ───────────────────────────────────────────────
MISSING=()
check_dep() {
    local label="$1" probe="$2" kind="$3"
    if command -v "$probe" >/dev/null 2>&1; then
        printf '  %s ok %s  %s\n' "$c_pink" "$c_r" "$label"
    else
        printf '  %sMISS%s  %s (%s)\n' "$c_crim" "$c_r" "$label" "$kind"
        MISSING+=("$label")
    fi
}

say "checking dependencies"
check_dep "quickshell (qs)"        "qs"            "required - the shell"
check_dep "hyprland"               "hyprland"      "compositor"
check_dep "pipewire (wpctl)"       "wpctl"         "volume + OSD"
check_dep "brightnessctl"          "brightnessctl" "brightness + OSD"
check_dep "networkmanager (nmcli)" "nmcli"         "wifi tile"
check_dep "bluez (bluetoothctl)"   "bluetoothctl"  "bluetooth tile"
check_dep "dunstctl"               "dunstctl"      "optional - DND parity"
check_dep "rofi"                   "rofi"          "app launcher pill"
check_dep "kitty"                  "kitty"         "terminal keybind"
check_dep "swww-daemon"            "swww-daemon"   "wallpaper"
check_dep "hyprlock"               "hyprlock"      "lock keybind/tile"
check_dep "hypridle"               "hypridle"      "idle daemon"
check_dep "grim"                   "grim"          "screenshots"
check_dep "wl-copy"                "wl-copy"       "clipboard"

if ! command -v qs >/dev/null 2>&1; then
    die "quickshell is required: install 'quickshell' (official repo / AUR) and re-run"
fi

for m in "${MISSING[@]:-}"; do
    [[ -z "$m" ]] && continue
    [[ "$m" == "quickshell (qs)" ]] && continue
    warn "missing: $m (related feature will be inert until installed)"
done

if command -v fc-list >/dev/null 2>&1; then
    if ! fc-list 2>/dev/null | grep -qi "JetBrainsMono Nerd Font"; then
        warn "JetBrainsMono Nerd Font not found - bar icons/glyphs will render wrong:"
        printf '    %spacman -S ttf-jetbrains-mono-nerd%s\n' "$c_b" "$c_r" >&2
    fi
fi

# ── backup + install ───────────────────────────────────────────────
TS="$(date +%Y%m%d-%H%M%S)"

backup() {
    local p="$1"
    if [[ -e "$p" && "$NO_BACKUP" -eq 0 ]]; then
        cp -r "$p" "${p}.bak.${TS}"
        say "backed up: ${c_dim}${p} -> ${p}.bak.${TS}${c_r}"
    fi
}

mkdir -p "$(dirname "$QS_DST")" "$HYPR_DST"
backup "$QS_DST"
backup "$CONF_DST"

mkdir -p "$QS_DST"
cp "$QS_SRC"/. "$QS_DST"/
cp "$HYPR_SRC/$CONF_NAME" "$CONF_DST"
say "installed shell       -> ${c_b}${QS_DST}${c_r}"
say "installed rice config -> ${c_b}${CONF_DST}${c_r}"

# ── hyprland.conf handling ─────────────────────────────────────────
HL_INSTALLED_BY_US=0

if [[ ! -f "$HLCONF_DST" ]]; then
    cp "$HYPR_SRC/$HLCONF_NAME" "$HLCONF_DST"
    HL_INSTALLED_BY_US=1
    say "installed hyprland config -> ${c_b}${HLCONF_DST}${c_r}"
elif (( WITH_HYPRCONF )); then
    backup "$HLCONF_DST"
    cp "$HYPR_SRC/$HLCONF_NAME" "$HLCONF_DST"
    HL_INSTALLED_BY_US=1
    say "replaced hyprland.conf (backup kept) -> ${c_b}${HLCONF_DST}${c_r}"
elif ! grep -q "yuno-rice.conf" "$HLCONF_DST"; then
    say "kept your existing hyprland.conf untouched."
    if (( DO_SOURCE )); then
        printf '\n# yuno liquid glass shell\nsource = %s\n' "$CONF_DST" >> "$HLCONF_DST"
        say "appended 'source = ${CONF_DST}' to it"
    else
        warn "it does not source the rice yet - add this line:"
        printf '    %ssource = %s%s\n' "$c_b" "$CONF_DST" "$c_r" >&2
        warn "(or re-run with --source, or use --with-hyprland to install the packaged one)"
    fi
fi

# ── done ───────────────────────────────────────────────────────────
say "all set."
cat <<EOF

  ${c_b}start the shell${c_r}     qs -p ~/.config/quickshell/yuno/shell.qml
                            (already wired via exec-once in the packaged hyprland.conf)
  ${c_b}reload hyprland${c_r}     hyprctl reload
  ${c_b}keybinds${c_r}            SUPER+Enter kitty | SUPER+D rofi | SUPER+1..8 workspaces
                            SUPER+L lock | SUPER+Q close | XF86 volume/brightness
  ${c_b}tweak the theme${c_r}     ${QS_DST}/Theme.qml
EOF
