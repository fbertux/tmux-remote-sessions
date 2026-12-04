# tmux-remote-sessions

Browse and attach to the tmux sessions running on your SSH hosts, right from
your local tmux.

Remote sessions behave like local ones: they show up in `choose-tree`, in
`#S` and in `switch-client`, but only while you are connected to them. Your
session list stays clean, and the remote sessions are one key away.

```text
┌──────────────────── remote sessions ────────────────────┐
│remote>                                                  │
│  4/4 ────────────────────────────────────────────────── │
│  Enter: attach  Esc: cancel                             │
│▌ foo_api                        3 win      connected    │
│  foo_build                      1 win                   │
│  bar_main                       2 win      attached     │
│  baz_logs                       1 win                   │
└─────────────────────────────────────────────────────────┘
```

## Features

- Lists the tmux sessions of all your SSH hosts in an
  [fzf](https://github.com/junegunn/fzf) popup, queried in parallel.
- Attaches to a remote session in a local session, so you switch between
  local and remote work with the usual tmux commands.
- Passes every key, including your prefix, to the remote tmux. No more
  pressing the prefix twice.
- Keeps your session list clean: a remote session is only listed while you
  are connected to it.
- Finds hosts in `~/.ssh/config` automatically, following `Include` lines.
- Shares one SSH connection per host, so listing and attaching are fast.
- Comes with a `tmux-remote` command to list and attach from any shell.

## How it works

Attaching to session `api` on host `foo` creates a local session named
`foo_api` whose only window runs:

```sh
ssh -t foo tmux attach-session -t =api
```

That local session is a *proxy*. It hides the local status bar and uses its
own key table, so every key goes to the remote tmux and it feels like being
attached to the remote server directly. One escape key, `F12` by default,
opens your local session list.

When you detach from the remote tmux, or the remote session ends, SSH exits
and the proxy session closes. The remote session itself is never touched.

## Requirements

- tmux 3.2 or later locally, and tmux on the remote hosts.
- SSH access with keys or an agent. Listing uses `BatchMode=yes`, so hosts
  that ask for a password are reported as failed.
- [fzf](https://github.com/junegunn/fzf) for the picker.
- bash 4 or later.

## Installation

### With tpm

Add the plugin to `~/.tmux.conf`:

```tmux
set -g @plugin 'fbertux/tmux-remote-sessions'
```

Then press `prefix` + `I` to install it.

### Manually

Clone the repository:

```sh
git clone https://github.com/fbertux/tmux-remote-sessions \
    ~/.tmux/plugins/tmux-remote-sessions
```

Load it from `~/.tmux.conf`:

```tmux
run-shell ~/.tmux/plugins/tmux-remote-sessions/remote-sessions.tmux
```

Reload the configuration with `tmux source-file ~/.tmux.conf`.

### The `tmux-remote` command

To use the command line interface, add the plugin's `bin` directory to your
`PATH`, for example in `~/.bashrc`:

```sh
PATH="$HOME/.tmux/plugins/tmux-remote-sessions/bin:$PATH"
```

## Usage

### Attach from tmux

1. Press `prefix` + `R` to open the picker. It lists the sessions of every
   host.
2. Type to filter, then press `Enter` to attach.

The picker marks sessions you are already `connected` to, and sessions that
another client has `attached` on the remote host. Hosts that cannot be
reached are listed in the picker header.

### Attach from a shell

```sh
tmux-remote ls                  # sessions on all hosts
tmux-remote ls foo bar          # sessions on some hosts
tmux-remote attach foo_api      # attach by local name
tmux-remote attach foo api      # attach by host and session
tmux-remote hosts               # hosts that are queried
```

`tmux-remote ls` prints one line per remote session:

```text
NAME       HOST  SESSION  WINDOWS  STATE
foo_api    foo   api      3        connected
foo_build  foo   build    1        -
bar_main   bar   main     2        attached
```

Inside tmux, `attach` switches the current client to the remote session.
Outside tmux, it attaches your terminal to the local tmux server, already on
the remote session, so your local sessions are one key away.

### Work in a remote session

Inside a remote session, every key goes to the remote tmux. Your prefix
opens the remote tmux's prefix table, and the status bar you see is the
remote one.

| Key | Action |
| --- | --- |
| `F12` | Open the local session list |
| `prefix` + `d` | Detach from the remote tmux and close the local session |

Pressing `F12` right after your prefix also works: the plugin cancels the
prefix that is pending in the remote tmux, so your next key is not taken as a
remote key binding.

To keep some of your local key bindings, list them in
[`@remote-sessions-local-keys`](#remote-sessions-local-keys). Your prefix
followed by one of these keys then runs your local binding, for example to go
back to the previous local session.

You can also close the local session from the session list: select it in
`choose-tree` and press `x`. Only the SSH connection ends; the remote session
keeps running.

> [!WARNING]
> Commands like `prefix` + `:kill-session` inside a remote session are run
> by the **remote** tmux and kill the remote session.

### Use it with other session pickers

Proxy sessions are tagged with two session options, so other scripts can
recognise them:

| Option | Value |
| --- | --- |
| `@remote-host` | SSH host, for example `foo` |
| `@remote-session` | Remote session name, for example `api` |

For example, to show the host in the status bar:

```tmux
set -g status-left '#{?@remote-host,[#{@remote-host}] ,}#S '
```

## Options

Set these in `~/.tmux.conf` before the plugin is loaded.

| Option | Default |
| --- | --- |
| `@remote-sessions-hosts` | all hosts in `~/.ssh/config` |
| `@remote-sessions-picker-key` | `R` |
| `@remote-sessions-escape-key` | `F12` |
| `@remote-sessions-escape-command` | `choose-tree -sOname` |
| `@remote-sessions-escape-global` | `on` |
| `@remote-sessions-local-keys` | none |
| `@remote-sessions-separator` | `_` |

### `@remote-sessions-hosts`

A space-separated list of SSH hosts to query:

```tmux
set -g @remote-sessions-hosts 'foo bar baz'
```

When it is not set, every concrete `Host` alias in `~/.ssh/config` is used.
`Include` directives are followed, and patterns containing `*`, `?` or `!`
are skipped.

### `@remote-sessions-picker-key`

The key, after the prefix, that opens the picker.

### `@remote-sessions-escape-key` and `@remote-sessions-escape-command`

The key that runs the escape command inside remote sessions, and the tmux
command it runs. Use any tmux command, for example a plain session list:

```tmux
set -g @remote-sessions-escape-command 'choose-tree -s'
```

Or open your own session picker in a popup. `run-shell` expands
`#{client_name}`, so the picker knows which client to switch:

```tmux
set -g @remote-sessions-escape-command \
    "run-shell -b \"tmux display-popup -c '#{client_name}' -E \
\\\"my-session-picker '#{client_name}'\\\"\""
```

### `@remote-sessions-escape-global`

When `on`, the escape key also works in local sessions. Set it to `off` to
bind the key only inside remote sessions, so local programs still receive
it.

### `@remote-sessions-local-keys`

A space-separated list of keys that, after your prefix, run your local
binding instead of the remote one:

```tmux
set -g @remote-sessions-local-keys 'b o'
```

With this, `prefix` + `b` in a remote session runs your local `prefix` + `b`
binding, for example `switch-client -l` to go back to the previous session.
Every other key after the prefix still goes to the remote tmux.

The prefix is sent to the remote tmux right away, so its status bar shows the
pending prefix. When you press a local key, the plugin cancels that prefix
and replays the key in your local `prefix` table, so your current binding is
used even if you change it after the plugin is loaded. This option needs
tmux 3.4 or later.

### `@remote-sessions-separator`

The text between the host and the session in local names. tmux replaces `:`
and `.` in session names with `_`, so they cannot be used.

## SSH connection sharing

Listing and attaching share one SSH master connection per host. The plugin
passes these options on the command line, so `~/.ssh/config` is not changed:

```text
ControlMaster=auto
ControlPath=~/.ssh/cm-%C
ControlPersist=10m
```

## Troubleshooting

### A host is always listed as failed

Check that `ssh -o BatchMode=yes <host> tmux list-sessions` works without a
prompt. Common causes are a password login, an unknown host key or `tmux`
not being in the remote `PATH` for non-interactive shells.

To stop querying hosts you do not use, set `@remote-sessions-hosts`.

### The picker does not open

Make sure `fzf` is in the `PATH` of the tmux server. Start tmux from a shell
where `fzf` works, or restart the tmux server after installing it.

### Keys do not reach the remote tmux

Another plugin may bind the same key in the root table. Proxy sessions use
their own `remote-sessions` key table, so only the escape key and the keys in
`@remote-sessions-local-keys` are handled locally; check
`tmux list-keys -T remote-sessions` and
`tmux list-keys -T remote-sessions-prefix`.

## License

[MIT](LICENSE)
