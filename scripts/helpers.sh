#!/usr/bin/env bash

HELPERS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck disable=SC2034
REMOTE_SESSIONS_TABLE="remote-sessions"
# shellcheck disable=SC2034
REMOTE_SESSIONS_PREFIX_TABLE="remote-sessions-prefix"

# Shared by the probes and the proxy panes, so one master connection per
# host serves every session.
SSH_CONTROL_OPTS=(
    -o ControlMaster=auto
    -o "ControlPath=~/.ssh/cm-%C"
    -o ControlPersist=10m
)

# Probes must never prompt and must not hang on unreachable hosts.
# shellcheck disable=SC2034
SSH_PROBE_OPTS=(-o BatchMode=yes -o ConnectTimeout=3)

get_tmux_option() {
    local option=$1 default=$2 value
    value=$(tmux show-option -gqv "$option" 2> /dev/null)
    printf '%s\n' "${value:-$default}"
}

display_message() {
    tmux display-message "remote-sessions: $*"
}

die() {
    printf 'tmux-remote: %s\n' "$*" >&2
    exit 1
}

get_separator() {
    get_tmux_option "@remote-sessions-separator" "_"
}

# Hosts from @remote-sessions-hosts, or every concrete Host in ~/.ssh/config.
get_hosts() {
    local hosts
    hosts=$(get_tmux_option "@remote-sessions-hosts" "")
    if [[ -n "$hosts" ]]; then
        tr -s '[:space:]' '\n' <<< "$hosts" | sed '/^$/d'
    else
        "$HELPERS_DIR/hosts.sh"
    fi
}

# Local session name for a remote session. tmux replaces ':' and '.' in
# session names with '_', so do the same to know the final name.
proxy_session_name() {
    local host=$1 session=$2 separator=$3 name
    name="${host}${separator}${session}"
    printf '%s\n' "${name//[.:]/_}"
}

# Print "name<TAB>host<TAB>session<TAB>dead" for every local proxy session.
local_proxies() {
    tmux list-sessions -F \
        $'#{session_name}\t#{@remote-host}\t#{@remote-session}\t#{pane_dead}' \
        2> /dev/null | awk -F '\t' '$2 != ""'
}

local_session_exists() {
    tmux has-session -t "=$1:" 2> /dev/null
}

# Shell command run inside the proxy pane.
proxy_command() {
    local host=$1 session=$2 remote_cmd
    remote_cmd="tmux attach-session -t $(printf '%q' "=$session")"
    printf '%q ' ssh "${SSH_CONTROL_OPTS[@]}" -t "$host" "$remote_cmd"
}

create_proxy() {
    local name=$1 host=$2 session=$3
    tmux new-session -d -s "$name" -n "$host:$session" \
        "$(proxy_command "$host" "$session")" \; \
        set-option -t "=$name:" @remote-host "$host" \; \
        set-option -t "=$name:" @remote-session "$session" \; \
        set-option -t "=$name:" key-table "$REMOTE_SESSIONS_TABLE" \; \
        set-option -t "=$name:" prefix None \; \
        set-option -t "=$name:" prefix2 None \; \
        set-option -t "=$name:" status off
}
