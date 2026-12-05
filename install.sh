#!/usr/bin/env bash
# Chess installer — a chess analysis board for macOS (Stockfish, reviews, menu bar).
#   curl -fsSL https://raw.githubusercontent.com/notshekhar/chess/main/install.sh | bash
#
# Installs:
#   /Applications/Chess.app      (or ~/Applications if /Applications isn't writable)
#   stockfish via Homebrew       (if it isn't installed and brew is there)
#
# Flags (curl | bash -s -- <flags>) — each maps to the env knob next to it:
#   -v, --version <vX.Y.Z>   pin a specific release        (CHESS_VERSION)
#       --source             build from source, not a release (CHESS_SOURCE=1)
#       --uninstall          remove Chess                  (CHESS_UNINSTALL=1)
#       --no-launch          don't start Chess after       (CHESS_NO_LAUNCH=1)
#   -h, --help
#
# Extra env knobs:
#   CHESS_REPO_SLUG   notshekhar/chess
#   CHESS_REF         main   (branch or tag used by --source)
#
# With no published release yet, it builds from source automatically (needs
# Go and the Xcode Command Line Tools: xcode-select --install).

set -euo pipefail

REPO_SLUG="${CHESS_REPO_SLUG:-notshekhar/chess}"
PIN_VERSION="${CHESS_VERSION:-}"
FROM_SOURCE="${CHESS_SOURCE:-0}"
UNINSTALL="${CHESS_UNINSTALL:-0}"
NO_LAUNCH="${CHESS_NO_LAUNCH:-0}"
SOURCE_REF="${CHESS_REF:-main}"
BUNDLE_ID="app.chess.board"
ASSET="Chess-macos.zip"
# SwiftUI Observation and MenuBarExtra windows are new in macOS 14.
MIN_MACOS=14

while [ $# -gt 0 ]; do
    case "$1" in
        -v|--version) PIN_VERSION="${2:-}"; shift 2 ;;
        --source) FROM_SOURCE=1; shift ;;
        --uninstall) UNINSTALL=1; shift ;;
        --no-launch) NO_LAUNCH=1; shift ;;
        -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'unknown flag: %s\n' "$1" >&2; exit 1 ;;
    esac
done

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    BOLD=$'\033[1m'; DIM=$'\033[2m'; VIOLET=$'\033[38;5;99m'; RED=$'\033[31m'; RESET=$'\033[0m'
else
    BOLD=""; DIM=""; VIOLET=""; RED=""; RESET=""
fi
bold() { printf '%s%s%s\n' "$BOLD" "$*" "$RESET"; }
dim()  { printf '%s%s%s\n' "$DIM" "$*" "$RESET"; }
err()  { printf '%s%s%s\n' "$RED" "$*" "$RESET" >&2; }
step() { printf '%s›%s %s\n' "$VIOLET" "$RESET" "$*"; }

need() { command -v "$1" >/dev/null 2>&1 || { err "missing required tool: $1"; exit 1; }; }

# A dead GitHub CDN address otherwise costs the OS's full 75s connect wait.
fetch() { curl --connect-timeout 10 "$@"; }

# `gh` signed in with access to the repo — lets this work while the repo is private.
have_gh() { command -v gh >/dev/null 2>&1 && gh api "repos/${REPO_SLUG}" --silent >/dev/null 2>&1; }

check_platform() {
    if [ "$(uname -s)" != "Darwin" ]; then
        err "Chess is a macOS app; this machine runs $(uname -s)."
        exit 1
    fi
    local major
    major="$(sw_vers -productVersion | cut -d. -f1)"
    if [ "$major" -lt "$MIN_MACOS" ]; then
        err "Chess needs macOS ${MIN_MACOS} or newer (this Mac has $(sw_vers -productVersion))."
        exit 1
    fi
}

# The engine the app analyses with. Found on PATH or in Homebrew's folders.
have_stockfish() {
    command -v stockfish >/dev/null 2>&1 || [ -x /opt/homebrew/bin/stockfish ] || [ -x /usr/local/bin/stockfish ]
}

ensure_stockfish() {
    if have_stockfish; then return 0; fi
    if command -v brew >/dev/null 2>&1; then
        step "Installing Stockfish (brew install stockfish)"
        brew install stockfish >/dev/null || err "Couldn't install Stockfish; run 'brew install stockfish' yourself."
    else
        err "Chess analyses with Stockfish, which isn't installed. Install it with Homebrew:"
        err "    brew install stockfish"
    fi
}

# Where the app goes: /Applications when we can write there, else ~/Applications.
app_dir() {
    if [ -w /Applications ]; then
        echo /Applications
    else
        mkdir -p "$HOME/Applications"
        echo "$HOME/Applications"
    fi
}

# Finds the installed Chess.app wherever a previous install put it.
existing_app() {
    local dir
    for dir in /Applications "$HOME/Applications"; do
        [ -d "$dir/Chess.app" ] && { echo "$dir/Chess.app"; return 0; }
    done
    return 1
}

quit_running() {
    osascript -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || true
    # Give it a moment to exit so the old bundle isn't replaced under it.
    local waited=0
    while pgrep -qx Chess && [ "$waited" -lt 10 ]; do
        sleep 0.5
        waited=$((waited + 1))
    done
}

# Prints the release tag, or nothing when the repo has no release yet.
resolve_tag() {
    if [ -n "$PIN_VERSION" ]; then
        case "$PIN_VERSION" in v*) echo "$PIN_VERSION" ;; *) echo "v$PIN_VERSION" ;; esac
        return 0
    fi
    local url
    url="$(fetch -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/${REPO_SLUG}/releases/latest" 2>/dev/null || true)"
    case "$url" in
        */tag/*) echo "${url##*/}"; return 0 ;;
    esac
    if have_gh; then
        gh release view --repo "$REPO_SLUG" --json tagName --jq .tagName 2>/dev/null || true
    fi
}

download_and_verify() {
    local tag="$1" work="$2"
    local base="https://github.com/${REPO_SLUG}/releases/download/${tag}"
    step "Downloading Chess ${tag}"
    if ! fetch -fsSL -o "$work/$ASSET" "$base/$ASSET" 2>/dev/null \
        || ! fetch -fsSL -o "$work/$ASSET.sha256" "$base/$ASSET.sha256" 2>/dev/null; then
        if have_gh; then
            gh release download "$tag" --repo "$REPO_SLUG" --dir "$work" --clobber \
                --pattern "$ASSET" --pattern "$ASSET.sha256" \
                || { err "Download failed for release ${tag}."; exit 1; }
        else
            err "Download failed: $base/$ASSET"
            exit 1
        fi
    fi

    step "Checking the download"
    (cd "$work" && shasum -a 256 -c "$ASSET.sha256" >/dev/null) \
        || { err "Checksum mismatch — the download is damaged. Nothing was installed."; exit 1; }
    ditto -x -k "$work/$ASSET" "$work/unzipped"
    BUILT_APP="$work/unzipped/Chess.app"
}

build_from_source() {
    local work="$1"
    need git
    if ! command -v swift >/dev/null 2>&1; then
        err "Building Chess needs Swift. Install the Command Line Tools first:"
        err "    xcode-select --install"
        exit 1
    fi
    if ! command -v go >/dev/null 2>&1; then
        err "Building Chess needs Go (its engine is written in Go):"
        err "    brew install go"
        exit 1
    fi
    step "Fetching the source (${SOURCE_REF})"
    if ! git clone -q --depth 1 --branch "$SOURCE_REF" "https://github.com/${REPO_SLUG}.git" "$work/src" 2>/dev/null; then
        if have_gh; then
            gh repo clone "$REPO_SLUG" "$work/src" -- -q --depth 1 --branch "$SOURCE_REF" \
                || { err "Couldn't clone ${REPO_SLUG}."; exit 1; }
        else
            err "Couldn't clone github.com/${REPO_SLUG}. If it's private, sign in with 'gh auth login' first."
            exit 1
        fi
    fi
    step "Building Chess (takes a minute or two the first time)"
    local log="$work/build.log"
    (cd "$work/src" && scripts/build-app.sh >"$log" 2>&1) \
        || { err "Build failed. Last lines of the log:"; tail -20 "$log" >&2; exit 1; }
    BUILT_APP="$work/src/build/app.noindex/Chess.app"
}

# Sets INSTALLED_APP rather than echoing it, so the step lines still print.
install_app() {
    local dest
    dest="$(app_dir)"
    quit_running
    local old
    while old="$(existing_app)"; do rm -rf "$old"; done
    step "Installing to ${dest}/Chess.app"
    ditto "$BUILT_APP" "$dest/Chess.app"
    # A browser download would be quarantined; clear it so Gatekeeper doesn't
    # ask about an app the user just chose to install.
    xattr -dr com.apple.quarantine "$dest/Chess.app" 2>/dev/null || true
    INSTALLED_APP="$dest/Chess.app"
}

uninstall() {
    quit_running
    local app removed=0
    while app="$(existing_app)"; do
        rm -rf "$app"
        step "Removed $app"
        removed=1
    done
    [ "$removed" = 1 ] || dim "Chess.app wasn't installed."
    dim "Your saved games are kept in ~/.chess. Stockfish is left installed."
}

main() {
    check_platform
    if [ "$UNINSTALL" = 1 ]; then
        uninstall
        return 0
    fi
    need curl
    need shasum
    need ditto

    # Global, not local: the EXIT trap runs after main has returned.
    WORK="$(mktemp -d)"
    trap 'rm -rf "$WORK"' EXIT

    local label
    if [ "$FROM_SOURCE" = 1 ]; then
        build_from_source "$WORK"
        label="from ${SOURCE_REF}"
    else
        local tag
        tag="$(resolve_tag)"
        if [ -n "$tag" ]; then
            download_and_verify "$tag" "$WORK"
            label="$tag"
        else
            dim "No published release yet — building from source instead."
            build_from_source "$WORK"
            label="from ${SOURCE_REF}"
        fi
    fi
    install_app
    ensure_stockfish

    if [ "$NO_LAUNCH" != 1 ]; then open "$INSTALLED_APP"; fi
    echo
    bold "Chess ${label} is installed. Look for the knight in your menu bar."
    dim "Import a game with ⌘I, save it with ⌘S. Re-run this script to upgrade."
}

main
