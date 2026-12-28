#!/usr/bin/env bash
# Files byte-compiled, as `make compile' does: each in an Emacs of its own
# (as a package manager may build them: a macro or a struct of another part
# known only through its require), a warning an error, JOBS at a time.
#
#   scripts/compile.sh EMACS [ARG...] -- FILE...
#
# EMACS and its ARGs compile a file (its load-path...). JOBS (default: the
# number of CPUs): Emacs at once; JOBS=1, one file after the other. A file
# failing doesn't stop the others. What a file's Emacs said is shown whole,
# under the file's name, once all have ended: those that failed last.
#
# The result doesn't depend on which file is compiled first: the FILEs' old
# .elc are removed, and the new ones put in place together, at the end. So
# each file loads the others from their source, never an .elc made a moment
# before (which lacks what its source loads only to compile), an old one or
# one half written. A file that fails is left without an .elc.
#
# Exit status: 0 every file compiled, 1 one didn't, 2 a wrong use, 130
# stopped.

set -o pipefail

case "${1:-}" in
  -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
esac

emacs=()
while [ $# -gt 0 ] && [ "$1" != -- ]; do emacs+=("$1"); shift; done
[ $# -gt 1 ] && [ ${#emacs[@]} -gt 0 ] || { echo "compile.sh: EMACS [ARG...] -- FILE..." >&2; exit 2; }
shift

JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}
[ "$JOBS" -ge 1 ] 2>/dev/null || JOBS=1

tmp=${TMPDIR:-/tmp}
run=$(mktemp -d "${tmp%/}/agent-workspace-telegram-compile.XXXXXX") || exit 2
trap 'rm -rf "${run:?}"' EXIT

# A process and its descendants, signalled, the deepest first (none of
# them left to init, unfound).
kill_tree() {
  local child
  for child in $(pgrep -P "$1"); do kill_tree "$child"; done
  kill -TERM "$1" 2>/dev/null
}

# In the background, the jobs ignore a Ctrl-C: they're stopped here.
stop() {
  trap '' INT TERM
  echo "compile.sh: stopped" >&2
  for job in $(jobs -p); do kill_tree "$job"; done
  wait
  exit 130
}
trap stop INT TERM

# FILE compiled, its .elc, output and exit status in the folder $run/N.
compile() {
  local dir=$run/$1 status=0
  COMPILE_TO=$dir/elc "${emacs[@]}" \
    --eval '(setq byte-compile-error-on-warn t
                  byte-compile-dest-file-function (lambda (_file) (getenv "COMPILE_TO")))' \
    -f batch-byte-compile "$2" >"$dir/log" 2>&1 </dev/null || status=$?
  echo "$status" >"$dir/status"
}

for file in "$@"; do rm -f "${file}c"; done

n=0
for file in "$@"; do
  while [ "$(jobs -pr | wc -l | tr -d ' ')" -ge "$JOBS" ]; do sleep 0.05; done
  n=$((n + 1))
  mkdir "$run/$n"
  compile "$n" "$file" &
done
wait

# What the file numbered N said, under its name.
said() {
  [ -s "$run/$1/log" ] || return 0
  printf '====== %s ======\n' "$2"
  cat "$run/$1/log"
}

# Those that failed said last, where a log's end shows them.
n=0 failed=() failures=()
for file in "$@"; do
  n=$((n + 1))
  status=$(cat "$run/$n/status" 2>/dev/null || echo '?')
  if [ "$status" != 0 ]; then
    failed+=("$file (exit status $status)")
    failures+=("$n")
    continue
  fi
  said "$n" "$file"
  # No .elc made: a file with no-byte-compile.
  if [ -f "$run/$n/elc" ] && ! mv -f "$run/$n/elc" "${file}c"; then
    failed+=("$file (its .elc not written)")
  fi
done
for n in "${failures[@]+"${failures[@]}"}"; do said "$n" "${!n}"; done

if [ ${#failed[@]} -gt 0 ]; then
  echo "Not compiled, ${#failed[@]} of $# files:"
  printf '  %s\n' "${failed[@]}"
  exit 1
fi
echo "Compiled $# files (${SECONDS} s, ${JOBS} at a time)"
