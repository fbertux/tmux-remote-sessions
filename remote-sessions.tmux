#!/usr/bin/env bash

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/scripts/helpers.sh"

main() {
    local picker_key escape_key escape_command escape_global picker escape
    picker_key=$(get_tmux_option "@remote-sessions-picker-key" "R")
    escape_key=$(get_tmux_option "@remote-sessions-escape-key" "F12")
    escape_command=$(get_tmux_option "@remote-sessions-escape-command" "choose-tree -sOname")
    escape_global=$(get_tmux_option "@remote-sessions-escape-global" "on")
    picker=$(printf '%q' "$CURRENT_DIR/scripts/picker.sh")
    escape=$(printf '%q' "$CURRENT_DIR/scripts/escape.sh")

    # run-shell expands #{client_name}; display-popup does not.
    tmux bind-key "$picker_key" run-shell -b \
        "tmux display-popup -c '#{client_name}' -E -w 60% -h 50% \
-T ' remote sessions ' \"$picker '#{client_name}'\""

    # Proxy sessions use their own key table, so every key except the
    # escape key is passed to the remote tmux. A single string argument is
    # parsed by tmux as a command. The escape script cancels a prefix that
    # was pressed before the escape key and is still pending remotely.
    tmux bind-key -T "$REMOTE_SESSIONS_TABLE" "$escape_key" \
        "run-shell -b \"$escape #{q:session_name}\" ; $escape_command"
    if [[ "$escape_global" == on ]]; then
        tmux bind-key -T root "$escape_key" "$escape_command"
    fi
}

main
