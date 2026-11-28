#!/usr/bin/env bash
# Attach to a remote tmux session through a local proxy session.
#
# Usage: attach.sh [-c client] <name>
#        attach.sh [-c client] <host> <session>
#
# Inside tmux (or with -c), the client switches to the proxy session.
# Outside tmux, the terminal attaches to the local server on that session.

set -u

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/helpers.sh"

# Print "name<TAB>host<TAB>session" for the matching remote session.
resolve() {
    local separator host
    local -a hosts=()

    if [[ $# -eq 2 ]]; then
        "$CURRENT_DIR/list.sh" --raw "$1" |
            awk -F '\t' -v s="$2" '$3 == s { print $1 "\t" $2 "\t" $3; exit }'
        return
    fi

    # Only ask the hosts the name can belong to.
    separator=$(get_separator)
    while IFS= read -r host; do
        [[ "$1" == "$(proxy_session_name "$host" "" "$separator")"* ]] &&
            hosts+=("$host")
    done < <(get_hosts)
    [[ ${#hosts[@]} -gt 0 ]] || return 0

    "$CURRENT_DIR/list.sh" --raw "${hosts[@]}" |
        awk -F '\t' -v n="$1" '$1 == n { print $1 "\t" $2 "\t" $3; exit }'
}

main() {
    local client="" match name host session proxy dead

    if [[ "${1:-}" == "-c" ]]; then
        client=$2
        shift 2
    fi
    [[ $# -eq 1 || $# -eq 2 ]] ||
        die "usage: tmux-remote attach <name> | <host> <session>"

    # Reuse a proxy that is already connected.
    if [[ $# -eq 1 ]]; then
        match=$(local_proxies | awk -F '\t' -v n="$1" \
            '$1 == n { print $1 "\t" $2 "\t" $3 "\t" $4; exit }')
    else
        match=$(local_proxies | awk -F '\t' -v h="$1" -v s="$2" \
            '$2 == h && $3 == s { print $1 "\t" $2 "\t" $3 "\t" $4; exit }')
    fi

    if [[ -n "$match" ]]; then
        IFS=$'\t' read -r name host session dead <<< "$match"
        if [[ "$dead" == 1 ]]; then
            tmux respawn-pane -k -t "=$name:" || die "cannot reconnect $name"
        fi
    else
        proxy=$(resolve "$@")
        [[ -n "$proxy" ]] || die "remote session not found: $*"
        IFS=$'\t' read -r name host session <<< "$proxy"
        if local_session_exists "$name"; then
            die "a local session named $name already exists"
        fi
        create_proxy "$name" "$host" "$session" ||
            die "cannot create session $name"
    fi

    if [[ -n "$client" ]]; then
        tmux switch-client -c "$client" -t "=$name:"
    elif [[ -n "${TMUX:-}" ]]; then
        tmux switch-client -t "=$name:"
    else
        exec tmux attach-session -t "=$name:"
    fi
}

main "$@"
