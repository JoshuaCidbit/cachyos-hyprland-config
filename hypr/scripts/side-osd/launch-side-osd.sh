#!/usr/bin/env bash
# launch-side-osd.sh — the bottom-edge hover osd, as its own quickshell
# instance. lucid's updater replaces ~/.config/quickshell, so this one lives
# under hypr/scripts, which the dotfiles sync keeps. -n is the seat belt, but
# hyprctl reload can still start this script while the previous copy is alive:
# terminate it first so a reload never stacks two sets of layer surfaces.
set -euo pipefail

# the installed copy, the same path hypr's autostart names
here="${HOME:?HOME is not set}/.config/hypr/scripts/side-osd"

# a checkout can run itself before the dotfiles are synced
if [[ ! -f "${here}/shell.qml" ]]; then
    here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
fi

# match the full command line so only this config is touched, never lucid's
# own quickshell instances
pattern="quickshell -p ${here}( |$)"

kill_instances() {
    local signal="$1"
    local pid

    while read -r pid; do
        [[ -n "${pid}" && "${pid}" != "$$" ]] || continue
        kill "-${signal}" "${pid}" 2>/dev/null || true
    done < <(pgrep -f -- "${pattern}" 2>/dev/null || true)
}

kill_instances TERM

# give the old instance a moment to release its layer surfaces; only escalate
# if it is still alive after two seconds
for _ in {1..20}; do
    pgrep -f -- "${pattern}" >/dev/null 2>&1 || break
    sleep 0.1
done
kill_instances KILL

exec quickshell -p "${here}" -n
