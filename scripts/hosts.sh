#!/usr/bin/env bash
# Print the concrete Host aliases from ~/.ssh/config, following Include
# directives and skipping wildcard or negated patterns.

set -u

SSH_DIR="$HOME/.ssh"
MAX_DEPTH=16

parse_config() {
    local file=$1 depth=$2 line keyword rest arg path
    local -a args
    [[ -r "$file" && $depth -le $MAX_DEPTH ]] || return 0

    while IFS= read -r line || [[ -n "$line" ]]; do
        line=${line%%#*}
        # Allow "Keyword=value" as well as "Keyword value".
        line=${line/=/ }
        read -r keyword rest <<< "$line"
        [[ -n "${keyword:-}" ]] || continue

        case ${keyword,,} in
            host)
                set -f
                for arg in $rest; do
                    arg=${arg//\"/}
                    [[ "$arg" == *[*?!]* ]] && continue
                    printf '%s\n' "$arg"
                done
                set +f
                ;;
            include)
                read -ra args <<< "$rest"
                for arg in "${args[@]}"; do
                    arg=${arg//\"/}
                    arg=${arg/#\~/$HOME}
                    [[ "$arg" == /* ]] || arg="$SSH_DIR/$arg"
                    # Unquoted on purpose: Include accepts glob patterns.
                    for path in $arg; do
                        [[ -f "$path" ]] && parse_config "$path" $((depth + 1))
                    done
                done
                ;;
        esac
    done < "$file"
}

parse_config "$SSH_DIR/config" 0 | awk '!seen[$0]++'
