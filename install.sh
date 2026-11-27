#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
usage() { echo 'Usage: sh install.sh [--upgrade | --cli-only] [built-MacUnlock.app]' >&2; exit 64; }
mode=install
case "${1:-}" in --upgrade) mode=upgrade; shift ;; --cli-only) mode=cli; shift ;; esac
[ "$#" -le 1 ] || usage
case "${1:-}" in -*) usage ;; esac
source_app=${1:-"$root/build/MacUnlock.app"}
bundle_id=${MAC_UNLOCK_BUNDLE_ID:-com.example.MacUnlock}
target="$HOME/Applications/MacUnlock.app"
cli="$HOME/.local/bin/mac-unlock"
install_cli() {
    mkdir -p "$HOME/.local/bin"
    cp "$root/bin/mac-unlock" "$cli.new.$$"
    chmod 755 "$cli.new.$$"
    mv -f "$cli.new.$$" "$cli"
}
if [ "$mode" = cli ]; then
    [ ! -L "$cli" ] || { echo 'Refused: CLI path is a symlink.' >&2; exit 2; }
    install_cli
    printf '%s\n' 'Updated ~/.local/bin/mac-unlock only.'
    exit 0
fi
[ "$(basename -- "$source_app")" = MacUnlock.app ] &&
[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$source_app/Contents/Info.plist" 2>/dev/null)" = "$bundle_id" ] || {
    echo "Refused: $source_app is not MacUnlock.app with identifier $bundle_id." >&2; exit 2; }
/usr/bin/codesign --verify --deep --strict "$source_app"
if [ "$mode" = install ]; then
    # Never silently replace an App identity, credential ACL or existing command.
    if [ -e "$target" ] || [ -L "$target" ] || [ -e "$cli" ] || [ -L "$cli" ]; then
        echo 'Installation refused: App or command already exists. Use --upgrade (same signing identity) or --cli-only.' >&2
        exit 2
    fi
    mkdir -p "$HOME/Applications"
    /usr/bin/ditto "$source_app" "$target"
    install_cli
    printf '%s\n' 'Installed MacUnlock.app and ~/.local/bin/mac-unlock. Configure permissions and masked setup yourself before unlocking.'
    exit 0
fi
# Upgrade: keep TCC/Keychain trust only when the designated requirement is unchanged.
[ -d "$target" ] && [ ! -L "$target" ] || { echo 'Upgrade refused: no installed App at ~/Applications/MacUnlock.app.' >&2; exit 2; }
[ ! -L "$cli" ] || { echo 'Upgrade refused: CLI path is a symlink.' >&2; exit 2; }
old_dr=$(/usr/bin/codesign -d -r- "$target" 2>&1 | sed -n 's/^designated => //p')
new_dr=$(/usr/bin/codesign -d -r- "$source_app" 2>&1 | sed -n 's/^designated => //p')
if [ -z "$old_dr" ] || [ "$old_dr" != "$new_dr" ]; then
    printf 'Upgrade refused: designated requirement differs.\n  installed: %s\n  new:       %s\nRebuild with the same MAC_UNLOCK_SIGN_IDENTITY and MAC_UNLOCK_BUNDLE_ID, or reinstall manually (fresh permissions and setup).\n' "${old_dr:-none (ad-hoc or unsigned)}" "${new_dr:-none (ad-hoc or unsigned)}" >&2
    exit 2
fi
case "$old_dr" in *cdhash*) echo 'Upgrade refused: ad-hoc (cdhash) requirement cannot match a rebuild; use a stable signing identity.' >&2; exit 2 ;; esac
backup="$HOME/Applications/.MacUnlock.app.bak-$(date +%Y%m%d%H%M%S)"
mv "$target" "$backup"
if ! /usr/bin/ditto "$source_app" "$target"; then
    rm -rf -- "$target"; mv "$backup" "$target"
    echo 'Upgrade failed; previous App restored.' >&2; exit 2
fi
install_cli
printf 'Upgraded MacUnlock.app (backup: %s) and ~/.local/bin/mac-unlock.\n' "$backup"
