# agent-fortunes

> Fine-tuned wisdom, one cookie at a time.

Fortune-cookie wisdom about AI coding agents, printed in your terminal.
Over a hundred fortunes (`agent-fortune --list` prints the exact count), one POSIX `sh` script, no dependencies (works without `fortune` installed).

```
$ agent-fortune
A test that passes on the first try was not testing anything.
```

## Install in 3 commands

```sh
git clone https://github.com/aion-llm/agent-fortunes && cd agent-fortunes
./test.sh
./install.sh shell        # prints a line for your rc file; or: ./install.sh claude
```

Run `bin/agent-fortune` directly any time. `--list` prints the entry count, `--json` prints `{"systemMessage": "..."}`. `--seed N` picks the same fortune for the same `N` (handy for demos and tests). `--match WORD` only picks among fortunes that contain `WORD`. `--all` prints every (matching) fortune, one paragraph each.
Every `install.sh` subcommand accepts `--dry-run` (shows what would change, changes nothing).

## Add an entry

Append to `fortunes/agent-fortunes`: your text (at most 2 lines), then a line containing only `%`. Run `./test.sh`.

## Integrations

| Command | What it does |
|---|---|
| `install.sh shell` | Prints (never writes) a line for your shell rc file. |
| `install.sh claude` | Adds a `SessionStart` hook to `~/.claude/settings.json`. Merges into existing JSON, backs the file up first (`settings.json.agent-fortunes.bak`), idempotent. |
| `install.sh uninstall` | Removes only our hook. If the file is unchanged since install, restores the original byte for byte; otherwise removes just our entry (keeping a `.pre-uninstall.bak`). |
| `install.sh opencode` | Prints a manual snippet. Installs nothing. |

### What `install.sh claude` writes

After it runs, `~/.claude/settings.json` gains one entry (the path below is wherever you cloned the repo):

```json
{
  "hooks": {
    "SessionStart": [
      { "hooks": [ { "type": "command", "command": "\"/path/to/agent-fortunes/bin/agent-fortune\" --json" } ] }
    ]
  }
}
```

Everything else in the file is left as it was. Run `./install.sh --dry-run claude` first to see the exact change.

### Claude Code: verified in the docs

Source: https://code.claude.com/docs/en/hooks

- Verified: hooks live in settings JSON as event → matcher group → handlers: `{"hooks":{"SessionStart":[{"matcher":"...","hooks":[{"type":"command","command":"..."}]}]}}`. `matcher` is optional; omitted matches every start (startup, resume, clear, compact, fork).
- Verified: plain stdout from a `SessionStart` hook on exit 0 is added to Claude's **context**, not shown to you. The universal JSON field `systemMessage` shows a message to the user and is not sent to Claude. So the hook runs `agent-fortune --json`, which emits `systemMessage`.
- Not verified: how `systemMessage` looks in your terminal (it is documented as a warning-style message) or in the IDE extensions. I did not run a live Claude Code session; the tests check only the JSON edits.

### OpenCode: verified in the docs, and what is not

Sources: https://opencode.ai/docs/plugins/, https://opencode.ai/docs/build/plugins, https://opencode.ai/docs/build/plugins/server

- Verified: plugins load from `.opencode/plugins/` or `~/.config/opencode/plugins/`, or via a `plugins` list in `opencode.json(c)`.
- Not found: the server-hooks page lists hooks such as `prompt`, `context`, `fork`, `compaction`; none is a session-start hook, and no event name for session start is documented. Showing text to the user is only documented as a synthetic session message or an experimental phone push.
- So there is **no clean, documented way** to run a command at session start, and this repo does not guess one. `install.sh opencode` only prints a manual snippet: an alias that runs `agent-fortune` before launching `opencode`.

## Tests

`./test.sh` runs everything under a temporary `HOME`; it never reads or writes your real dotfiles.

## License

MIT. See [LICENSE](LICENSE). More at https://github.com/aion-llm
