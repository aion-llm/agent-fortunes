#!/bin/sh
# Runs everything against a temporary HOME. Never touches real dotfiles.
set -u
here=$(cd "$(dirname "$0")" && pwd -P)
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME/.claude"
S="$HOME/.claude/settings.json"
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
check() { if [ "$1" = 0 ]; then ok "$2"; else bad "$2"; fi; }

F="$here/fortunes/agent-fortunes"
n=$(awk 'BEGIN{RS="\n%\n"} /[^[:space:]]/{n++} END{print n+0}' "$F")
[ "$n" -ge 100 ] && [ "$("$here/bin/agent-fortune" --list)" = "$n" ]; check $? "fortune file parses ($n entries, --list matches)"
bad_lines=$(awk 'BEGIN{RS="\n%\n"} {c=split($0,a,"\n"); if(a[c]=="")c--; if(c>2)print NR}' "$F")
[ -z "$bad_lines" ]; check $? "every entry is at most 2 lines"
dups=$(awk 'BEGIN{RS="\n%\n"} /[^[:space:]]/{k=tolower($0); gsub(/[[:space:]]+/," ",k); if(k in s)print; s[k]=1}' "$F")
[ -z "$dups" ]; check $? "no duplicate fortunes"
grep -q -i -E '/(Users|home)/|@[a-z0-9-]+\.[a-z]{2,}|https?://|(sk|ghp|gho)[-_][A-Za-z0-9]{8,}' "$F"; [ $? = 1 ]; check $? "no paths, emails, links or tokens in fortunes"
out=$("$here/bin/agent-fortune"); [ -n "$out" ] && ! printf '%s' "$out" | grep -q '^%$'; check $? "agent-fortune prints an entry"
[ "$("$here/bin/agent-fortune" --seed 5)" = "$("$here/bin/agent-fortune" --seed 5)" ]; check $? "--seed is repeatable"
"$here/bin/agent-fortune" --seed nope 2>/dev/null; [ $? = 2 ]; check $? "--seed rejects a non-number"
"$here/bin/agent-fortune" --match TESTS | grep -qi tests; check $? "--match picks a fortune containing the word"
"$here/bin/agent-fortune" --match zzzqqq 2>/dev/null; [ $? = 1 ]; check $? "--match with no hit exits 1"
[ "$("$here/bin/agent-fortune" --all | awk 'BEGIN{RS=""} END{print NR}')" = "$n" ]; check $? "--all prints every fortune as its own paragraph"
"$here/bin/agent-fortune" --all --json >/dev/null 2>&1; [ $? = 2 ]; check $? "--all with --json is rejected"
"$here/bin/agent-fortune" --json | python3 -c 'import json,sys;json.load(sys.stdin)["systemMessage"]'; check $? "--json is valid JSON"

cat > "$S" <<'J'
{"model":"x","permissions":{"allow":["Bash(ls)"]},"hooks":{"SessionStart":[{"matcher":"startup","hooks":[{"type":"command","command":"echo hi"}]}],"Stop":[{"hooks":[{"type":"command","command":"true"}]}]}}
J
cp "$S" "$T/orig.json"

sh "$here/install.sh" --dry-run claude >/dev/null; cmp -s "$S" "$T/orig.json"; check $? "claude --dry-run changes nothing"
sh "$here/install.sh" claude >/dev/null; check $? "claude install runs"
python3 - "$S" <<'PY'; check $? "unrelated settings survive, hook added"
import json,sys
d=json.load(open(sys.argv[1]))
assert d["model"]=="x" and d["permissions"]["allow"]==["Bash(ls)"] and "Stop" in d["hooks"]
cmds=[h["command"] for g in d["hooks"]["SessionStart"] for h in g["hooks"]]
assert "echo hi" in cmds and sum("agent-fortune" in c for c in cmds)==1
PY
cp "$S" "$T/once.json"
sh "$here/install.sh" claude >/dev/null; cmp -s "$S" "$T/once.json"; check $? "install is idempotent"
sh "$here/install.sh" --dry-run uninstall >/dev/null; cmp -s "$S" "$T/once.json"; check $? "uninstall --dry-run changes nothing"
sh "$here/install.sh" uninstall >/dev/null; cmp -s "$S" "$T/orig.json"; check $? "uninstall restores original byte for byte"

# edited in between: falls back to surgical removal
sh "$here/install.sh" claude >/dev/null
python3 - "$S" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); d["extra"]=1; json.dump(d,open(sys.argv[1],"w"))
PY
sh "$here/install.sh" uninstall >/dev/null
python3 - "$S" <<'PY'; check $? "uninstall after later edits removes only our entry"
import json,sys
d=json.load(open(sys.argv[1]))
assert d["extra"]==1 and d["model"]=="x"
cmds=[h["command"] for g in d["hooks"]["SessionStart"] for h in g["hooks"]]
assert cmds==["echo hi"]
PY

# fresh HOME with no settings file
rm -rf "$HOME/.claude"
sh "$here/install.sh" claude >/dev/null && [ -f "$S" ]; check $? "install creates file when missing"
sh "$here/install.sh" uninstall >/dev/null; [ ! -e "$S" ]; check $? "uninstall removes file we created"

sh "$here/install.sh" shell | grep -q agent-fortune; check $? "shell prints a line"
sh "$here/install.sh" opencode | grep -q 'no documented'; check $? "opencode prints manual note"
[ ! -e "$HOME/.zshrc" ] && [ ! -e "$HOME/.bashrc" ]; check $? "no rc files written"

[ "$fail" = 0 ] && echo "ALL PASSED" || { echo "SOME FAILED"; exit 1; }
