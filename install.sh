#!/bin/sh
# install.sh: optional integrations for agent-fortune.
# Usage: install.sh [--dry-run] <shell|claude|opencode|uninstall>
#   shell      print a line for your shell rc file (writes nothing)
#   claude     add a SessionStart hook to $HOME/.claude/settings.json
#   opencode   print a manual snippet (no documented session-start hook)
#   uninstall  remove our Claude Code hook (restores the original file
#              byte for byte when nothing else changed it since)
set -u
here=$(cd "$(dirname "$0")" && pwd -P)
bin="$here/bin/agent-fortune"
dry=0; cmd=""
for a in "$@"; do
  case "$a" in
    --dry-run) dry=1 ;;
    -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    shell|claude|opencode|uninstall) cmd=$a ;;
    *) echo "install.sh: unknown argument $a" >&2; exit 2 ;;
  esac
done
[ -n "$cmd" ] || { echo "usage: install.sh [--dry-run] shell|claude|opencode|uninstall" >&2; exit 2; }

case "$cmd" in
  shell)
    echo "# add this line to your shell rc file (~/.zshrc, ~/.bashrc):"
    echo "[ -x \"$bin\" ] && \"$bin\""
    ;;
  opencode)
    cat <<MSG
OpenCode has no documented session-start hook, so nothing is installed.
Manual option: run the fortune when you launch it, e.g. add to your rc file:
  alias opencode='"$bin"; command opencode'
MSG
    ;;
  claude|uninstall)
    [ -n "${HOME:-}" ] || { echo "HOME is not set" >&2; exit 1; }
    command -v python3 >/dev/null 2>&1 || { echo "python3 is required" >&2; exit 1; }
    AF_CMD=$cmd AF_DRY=$dry AF_BIN="$bin" exec python3 -I - <<'PY'
import hashlib, json, os, shutil, sys
cmd, dry, binp = os.environ["AF_CMD"], os.environ["AF_DRY"] == "1", os.environ["AF_BIN"]
path = os.path.join(os.environ["HOME"], ".claude", "settings.json")
bak, state = path + ".agent-fortunes.bak", path + ".agent-fortunes.state"
hook_cmd = '"%s" --json' % binp
MARK = "agent-fortune"
def say(m): print(("[dry-run] " if dry else "") + m)
def sha(b): return hashlib.sha256(b).hexdigest()
def ours(h): return h.get("type") == "command" and MARK in h.get("command", "")

existed = os.path.exists(path)
raw = open(path, "rb").read() if existed else b""
if existed:
    try: data = json.loads(raw.decode("utf-8") or "{}")
    except Exception as e: sys.exit("refusing to touch %s: not valid JSON (%s)" % (path, e))
    if not isinstance(data, dict): sys.exit("refusing: top level is not an object")
else: data = {}

if cmd == "claude":
    groups = data.setdefault("hooks", {}).setdefault("SessionStart", [])
    if any(ours(h) for g in groups for h in g.get("hooks", [])):
        say("already installed in %s; nothing to do" % path); sys.exit(0)
    groups.append({"hooks": [{"type": "command", "command": hook_cmd}]})
    new = (json.dumps(data, indent=2) + "\n").encode()
    say("would add SessionStart hook %s to %s" % (hook_cmd, path) if dry else "adding SessionStart hook to %s" % path)
    if dry: sys.exit(0)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if not os.path.exists(state):
        if existed: shutil.copy2(path, bak)
        json.dump({"existed": existed}, open(state, "w"))
    open(path, "wb").write(new)
    st = json.load(open(state)); st["sha"] = sha(new); json.dump(st, open(state, "w"))
    say("done (backup: %s)" % (bak if existed else "none, file did not exist"))
else:
    if not existed: say("nothing to uninstall (%s missing)" % path); sys.exit(0)
    groups = data.get("hooks", {}).get("SessionStart", [])
    if not any(ours(h) for g in groups for h in g.get("hooks", [])):
        say("our hook is not present; nothing to do"); sys.exit(0)
    st = json.load(open(state)) if os.path.exists(state) else {}
    if st.get("sha") == sha(raw) and (os.path.exists(bak) or not st.get("existed", True)):
        if dry: say("would restore original %s" % path); sys.exit(0)
        if st.get("existed"): shutil.copy2(bak, path)
        else: os.remove(path)
        for f in (bak, state):
            if os.path.exists(f): os.remove(f)
        say("restored original settings"); sys.exit(0)
    for g in groups: g["hooks"] = [h for h in g.get("hooks", []) if not ours(h)]
    data["hooks"]["SessionStart"] = [g for g in groups if g.get("hooks")]
    if not data["hooks"]["SessionStart"]: del data["hooks"]["SessionStart"]
    if not data["hooks"]: del data["hooks"]
    say("would remove our hook entry from %s" % path if dry else "removing our hook entry from %s" % path)
    if dry: sys.exit(0)
    shutil.copy2(path, path + ".pre-uninstall.bak")
    open(path, "w").write(json.dumps(data, indent=2) + "\n")
    for f in (bak, state):
        if os.path.exists(f): os.remove(f)
PY
    ;;
esac
