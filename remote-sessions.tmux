#!/usr/bin/env bash

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/scripts/helpers.sh"

# Make the prefix followed by one of the local keys run the local prefix
# binding of that key. The prefix is still sent to the remote tmux at once,
# so its prefix indicator works, and any other key is passed on unchanged.
# The escape script cancels the remote prefix, and send-keys -K replays the
# key in the local prefix table.
bind_local_keys() {
    local escape=$1 local_keys prefix key
    local_keys=$(get_tmux_option "@remote-sessions-local-keys" "")
    prefix=$(tmux show-option -gqv prefix)
    [[ -n "$local_keys" && -n "$prefix" && "$prefix" != None ]] || return 0

    tmux bind-key -T "$REMOTE_SESSIONS_TABLE" "$prefix" \
        send-keys "$prefix" '\;' \
        switch-client -T "$REMOTE_SESSIONS_PREFIX_TABLE"
    # Without a key, send-keys sends the key that was pressed.
    tmux bind-key -T "$REMOTE_SESSIONS_PREFIX_TABLE" Any send-keys
    for key in $local_keys; do
        tmux bind-key -T "$REMOTE_SESSIONS_PREFIX_TABLE" "$key" \
            run-shell -b "$escape #{q:session_name}" '\;' \
            switch-client -T prefix '\;' \
            send-keys -K "$key"
    done
}

main() {
    local picker_key escape_key escape_command escape_global picker escape
    picker_key=$(get_tmux_option "@remote-sessions-picker-key" "R")
    escape_key=$(get_tmux_option "@remote-sessions-escape-key" "F12")
    escape_command=$(get_tmux_option "@remote-sessions-escape-command" "choose-tree -sOname")
    escape_global=$(get_tmux_option "@remote-sessions-escape-global" "on")
    picker=$(printf '%q' "$CURRENT_DIR/scripts/picker.sh")
    escape=$(printf '%q' "$CURRENT_DIR/scripts/escape.sh")

    # Start from empty tables, so reloading drops keys that were removed.
    tmux unbind-key -a -T "$REMOTE_SESSIONS_TABLE" 2> /dev/null
    tmux unbind-key -a -T "$REMOTE_SESSIONS_PREFIX_TABLE" 2> /dev/null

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

    bind_local_keys "$escape"
}

main
