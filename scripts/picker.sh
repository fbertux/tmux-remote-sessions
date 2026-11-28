#!/usr/bin/env bash
# fzf picker for remote sessions, run inside a tmux popup.
#
# Usage: picker.sh <client>

set -u

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/helpers.sh"

main() {
    local client=${1:-} list errors header selection


    command -v fzf > /dev/null || {
        echo "tmux-remote: fzf is required for the picker"
        read -rsn1
        exit 1
    }

    printf 'Loading remote sessions...'
    errfile=$(mktemp "${TMPDIR:-/tmp}/tmux-remote-sessions.XXXXXX") || exit 1
    trap 'rm -f "$errfile"' EXIT
    list=$("$CURRENT_DIR/list.sh" --raw 2> "$errfile")
    errors=$(sed 's/^tmux-remote: //' "$errfile")
    printf '\r\033[K'

    if [[ -z "$list" ]]; then
        echo "No remote sessions found."
        [[ -n "$errors" ]] && echo "$errors"
        read -rsn1
        exit 0
    fi

    header="Enter: attach  Esc: cancel"
    [[ -n "$errors" ]] && header+=$'\n'"$errors"

    selection=$(awk -F '\t' '{
            printf "%s\t%-30s %-10s %s\n", $1, $1, $4 " win", $5
        }' <<< "$list" |
        fzf --delimiter '\t' --with-nth 2 --no-sort --reverse \
            --prompt 'remote> ' --header "$header") || exit 0

    "$CURRENT_DIR/attach.sh" ${client:+-c "$client"} "${selection%%$'\t'*}" || {
        read -rsn1
        exit 1
    }
}

main "$@"
