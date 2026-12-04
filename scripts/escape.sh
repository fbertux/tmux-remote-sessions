#!/usr/bin/env bash
# Cancel a pending prefix in the remote tmux of a proxy session.
#
# Usage: escape.sh <name>
#
# The prefix key is passed to the remote tmux, but the escape key is not, so
# the remote client would keep waiting for the rest of the key binding.

set -u

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/helpers.sh
source "$CURRENT_DIR/helpers.sh"

main() {
    local name=${1:?usage: escape.sh <name>} host session remote_cmd

    host=$(tmux show-option -qv -t "=$name:" @remote-host 2> /dev/null)
    session=$(tmux show-option -qv -t "=$name:" @remote-session 2> /dev/null)
    [[ -n "$host" && -n "$session" ]] || exit 0

    remote_cmd="tmux list-clients -t $(printf '%q' "=$session") \
-F '#{client_prefix} #{client_name}' 2> /dev/null |
while read -r prefix client; do
    [ \"\$prefix\" = 1 ] && tmux switch-client -c \"\$client\" -T root
done; true"

    # A failure must not be reported: run-shell would put the proxy pane in
    # view mode, which takes the keys meant for the remote tmux.
    # remote_cmd is built and quoted locally on purpose.
    # shellcheck disable=SC2029
    ssh "${SSH_CONTROL_OPTS[@]}" "${SSH_PROBE_OPTS[@]}" "$host" "$remote_cmd" \
        < /dev/null > /dev/null 2>&1 || true
}

main "$@"
