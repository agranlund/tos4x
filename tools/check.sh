#!/bin/sh
# RAVEN: compare files with "crc size D:\path" lines (POSIX cksum), as the runner's check.
# usage: check.sh listfile root      D:\ is root; names are matched without case
list=$1 root=$2
ok=0 bad=0 miss=0

find_ci() {
	f=$root
	for c in $(echo "$1" | tr '\\' ' '); do
		n=$(ls -1 "$f" 2>/dev/null | grep -ix -- "$c" | head -1)
		[ -n "$n" ] || return 1
		f=$f/$n
	done
	echo "$f"
}

tr -d '\r' < "$list" | {
	while read -r crc size path; do
		case $crc in ''|\#*) continue ;; esac
		if ! f=$(find_ci "${path#?:\\}") || [ ! -f "$f" ]; then
			echo "MISSING   $path"; miss=$((miss + 1))
		elif [ "$(cksum < "$f" | awk '{print $1, $2}')" = "$crc $size" ]; then
			ok=$((ok + 1))
		else
			echo "DIFFERS   $path"; bad=$((bad + 1))
		fi
	done
	echo "CHECK $list identical $ok differs $bad missing $miss"
	[ $((bad + miss)) -eq 0 ]
}
