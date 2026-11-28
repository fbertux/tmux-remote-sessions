#!/usr/bin/env bash
# List the tmux sessions of the remote hosts.
#
# Usage: list.sh [--raw] [host...]
#
# --raw prints "name<TAB>host<TAB>session<TAB>windows<TAB>state" lines.
# Hosts that cannot be queried are reported on stderr.

set -u

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/helpers.sh"

probe_hosts() {
    local tmpdir=$1 i
    shift
    local -a hosts=("$@")

    for i in "${!hosts[@]}"; do
        (
            ssh "${SSH_CONTROL_OPTS[@]}" "${SSH_PROBE_OPTS[@]}" "${hosts[$i]}" \
                "tmux list-sessions -F '#{session_name}	#{session_windows}	#{session_attached}'" \
                < /dev/null > "$tmpdir/$i.out" 2> "$tmpdir/$i.err"
            echo $? > "$tmpdir/$i.rc"
        ) &
    done
    wait
}

main() {
    local raw=0 separator i host rc err name session windows attached
    local state dead
    local -a hosts failed=()
    local -A proxies=()

    if [[ "${1:-}" == "--raw" ]]; then
        raw=1
        shift
    fi

    if [[ $# -gt 0 ]]; then
        hosts=("$@")
    else
        mapfile -t hosts < <(get_hosts)
    fi
    [[ ${#hosts[@]} -gt 0 ]] || die "no hosts found"

    separator=$(get_separator)
    tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/tmux-remote-sessions.XXXXXX") || exit 1
    trap 'rm -rf "$tmpdir"' EXIT

    probe_hosts "$tmpdir" "${hosts[@]}"

    # A host without a running tmux server simply has no sessions.
    for i in "${!hosts[@]}"; do
        rc=$(cat "$tmpdir/$i.rc")
        err=$(cat "$tmpdir/$i.err")
        if [[ "$rc" == 255 || "$rc" == 127 ]] || { [[ "$rc" != 0 ]] &&
            ! grep -qE 'no server running|error connecting to' <<< "$err"; }; then
            failed+=("${hosts[$i]}")
        fi
    done

    while IFS=$'\t' read -r name host session dead; do
        [[ "$dead" == 1 ]] && continue
        proxies["$host"$'\t'"$session"]=$name
    done < <(local_proxies)

    {
        [[ $raw == 1 ]] || printf 'NAME\tHOST\tSESSION\tWINDOWS\tSTATE\n'
        for i in "${!hosts[@]}"; do
            host=${hosts[$i]}
            [[ "$(cat "$tmpdir/$i.rc")" == 0 ]] || continue

            while IFS=$'\t' read -r session windows attached; do
                [[ -n "$session" ]] || continue
                name=${proxies["$host"$'\t'"$session"]:-}
                if [[ -n "$name" ]]; then
                    state="connected"
                else
                    name=$(proxy_session_name "$host" "$session" "$separator")
                    state=""
                    [[ "$attached" -gt 0 ]] 2> /dev/null && state="attached"
                fi
                if [[ $raw == 1 ]]; then
                    printf '%s\t%s\t%s\t%s\t%s\n' \
                        "$name" "$host" "$session" "$windows" "$state"
                else
                    printf '%s\t%s\t%s\t%s\t%s\n' \
                        "$name" "$host" "$session" "$windows" "${state:--}"
                fi
            done < "$tmpdir/$i.out"
        done
    } | if [[ $raw == 1 ]]; then cat; else column -t -s $'\t'; fi

    if [[ ${#failed[@]} -gt 0 ]]; then
        printf 'tmux-remote: failed: %s\n' "${failed[*]}" >&2
    fi
}

main "$@"
