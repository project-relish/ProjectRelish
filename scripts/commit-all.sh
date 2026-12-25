#!/bin/bash
# Commit everything changed in every Relish repo with one message, after a check for files that should not go in.
#   bash scripts/commit-all.sh "MESSAGE"        commit (each repo on the branch it is on)
#   bash scripts/commit-all.sh --push           push those branches
# Nothing is committed anywhere if any repo has a new file over 2 MB, a firmware, image or crash file, or wlan.conf.
set -u
[ $# -eq 1 ] || { sed -n 2,5p "$0"; exit 2; }
cd "$(dirname "$0")/../.." || exit 1
repos="ProjectRelish relish-gpu relish-userland relish-device-hotdogg relish-device-guacamole relish-device-hotdog relish-xnu-sm8150 relish-shim project-relish.github.io"
r2=; for r in $repos; do if [ -e "$r/.git" ]; then r2="$r2 $r"; else echo "(skipping $r: no git repository there)"; fi; done; repos=$r2
if [ "$1" = --push ]; then
	for r in $repos; do echo "== $r ($(git -C "$r" branch --show-current))"; git -C "$r" push origin HEAD || exit 1; done
	exit 0
fi
bad=0
for r in $repos; do
	while IFS= read -r -d '' f; do
		[ -f "$r/$f" ] || continue
		n=$(wc -c < "$r/$f")
		case "$f" in
		*.img | *.ips | *.mbn | *.mdt | *.b0[0-9] | *.metallib | *.dylib | *.tar | *wlan.conf) echo "NOT for a repo: $r/$f"; bad=1 ;;
		*) [ "$n" -gt 2000000 ] && { echo "over 2 MB: $r/$f ($n bytes)"; bad=1; } ;;
		esac
	done < <(git -C "$r" ls-files -z --others --exclude-standard)
done
[ $bad = 0 ] || { echo "nothing committed"; exit 1; }
for r in $repos; do
	echo "== $r ($(git -C "$r" branch --show-current))"
	git -C "$r" add -A || exit 1
	if git -C "$r" diff --cached --quiet; then echo "   nothing changed"; continue; fi
	git -C "$r" diff --cached --shortstat
	git -C "$r" commit -q -m "$1" || exit 1
	git -C "$r" log --oneline -1
done
