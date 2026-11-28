#!/bin/bash
# mutate.sh APP FILE OLD NEW  — apply one regression to a copy, run checks, report what failed
app=$1; f=$2; old=$3; new=$4
tmp=$(mktemp -d); cp -r "$app"/. "$tmp"
${PYTHON:-python3} - "$tmp/$f" "$old" "$new" <<'P'
import sys; p,o,n=sys.argv[1:]; s=open(p).read(); assert s.count(o)==1, "pattern not unique: "+o; open(p,'w').write(s.replace(o,n))
P
out=$(timeout 200 "$(dirname "$0")/preview.sh" "$tmp" /tmp/mut checks 2>&1 | grep "CHECK FAILED" | sed 's/QML PROBLEM: CHECK FAILED: //')
echo "  undo: ${old:0:60}"; echo "${out:-    (nothing caught!)}" | sed 's/^/    caught: /'
rm -rf "$tmp"
