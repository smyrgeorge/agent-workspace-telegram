#!/usr/bin/env bash
# melpazoid <https://github.com/riscy/melpazoid>: the checks MELPA's reviewers
# run on a recipe (its build, package-lint, byte-compile, checkdoc, and its
# own), in a container with the newest Emacs, as `make melpazoid' and CI run
# them.
#
# Agent workspace, which Agent workspace Telegram is built on, and Agent UI
# under it aren't on MELPA yet: melpazoid would leave them out of its image,
# and nothing of Agent workspace Telegram compiles without them. So they're
# installed there, from AGENT_UI and AGENT_WORKSPACE (working copies,
# default .deps/agent-ui and .deps/agent-workspace, `make deps' clones
# them): each made into a package's tar, served to the image's build over
# HTTP for the time it takes, installed with package.el in a step of its
# own, after MELPA's packages (its Package-Requires, theirs too), Agent UI
# first. Docker keeps MELPA's step from a run to the next while they and
# melpazoid stay the same (a day at most: melpazoid dates it), and theirs
# while their files do. Gone once both are on MELPA.
#
#   scripts/melpazoid.sh
#
# Needs Docker, python3 and git. MELPAZOID (default .deps/melpazoid) is
# melpazoid's clone (cloned if it isn't there); AGENT_UI_HOST, how the build
# reaches this machine (default: host.docker.internal on macOS, the bridge's
# 172.17.0.1 on Linux); AGENT_UI_PORT, the port they're served on (8765).
# WARN_IS_ERROR (default true): a warning fails the run too.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DEPS=${DEPS_DIR:-$ROOT/.deps}
MELPAZOID=${MELPAZOID:-$DEPS/melpazoid}
AGENT_UI=${AGENT_UI:-$DEPS/agent-ui}
AGENT_WORKSPACE=${AGENT_WORKSPACE:-$DEPS/agent-workspace}
PORT=${AGENT_UI_PORT:-8765}
if [ -z "${AGENT_UI_HOST:-}" ]; then
  if [ "$(uname)" = Darwin ]; then AGENT_UI_HOST=host.docker.internal; else AGENT_UI_HOST=172.17.0.1; fi
fi
RECIPE=${RECIPE:-'(agent-workspace-telegram :fetcher github :repo "smyrgeorge/agent-workspace-telegram")'}

case "${1:-}" in
  -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
esac
command -v docker >/dev/null || { echo "melpazoid.sh: needs Docker" >&2; exit 2; }
command -v python3 >/dev/null || { echo "melpazoid.sh: needs python3" >&2; exit 2; }
[ -f "$AGENT_UI/agent-ui.el" ] || { echo "melpazoid.sh: no Agent UI in $AGENT_UI: make deps" >&2; exit 2; }
[ -f "$AGENT_WORKSPACE/agent-workspace.el" ] ||
  { echo "melpazoid.sh: no Agent workspace in $AGENT_WORKSPACE: make deps" >&2; exit 2; }
[ -d "$MELPAZOID" ] || git clone --depth 1 https://github.com/riscy/melpazoid "$MELPAZOID"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/agent-workspace-telegram-melpazoid.XXXXXXXXXX")
server=
cleanup() { [ -n "$server" ] && kill "$server" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT

# NAME from its working copy DIR as package.el installs a multi-file
# package: NAME-VERSION/ with its NAME-pkg.el (SUMMARY its description),
# its FOLDERs too, in a tar. Its tar's name printed.
package_tar() {
  local name=$1 dir=$2 summary=$3 version requires pkg folder
  shift 3
  version=$(sed -n 's/^;; Version: *//p' "$dir/$name.el" | head -1)
  requires=$(sed -n 's/^;; Package-Requires: *//p' "$dir/$name.el" | head -1)
  pkg="$name-$version"
  mkdir -p "$tmp/$pkg"
  cp "$dir/$name"*.el "$tmp/$pkg/"
  rm -f "$tmp/$pkg/$name-autoloads.el"
  for folder in "$@"; do
    [ -d "$dir/$folder" ] && cp -R "$dir/$folder" "$tmp/$pkg/"
  done
  printf '(define-package "%s" "%s" "%s" (quote %s))\n' \
    "$name" "$version" "$summary" "$requires" >"$tmp/$pkg/$name-pkg.el"
  (cd "$tmp" && tar -cf "$pkg.tar" "$pkg")
  printf '%s' "$pkg"
}

ui=$(package_tar agent-ui "$AGENT_UI" "A canvas where coding agents show their work" bin skills assets)
workspace=$(package_tar agent-workspace "$AGENT_WORKSPACE" "A crew of coding agents on one project" bin starters)
# Their hash in their step's script, so that Docker's cache keeps none older
# than the working copies': of their files, not of the tars, whose times
# change each run.
hash=$(cd "$tmp" && { find "$ui" "$workspace" -type f -exec shasum -a 256 {} +;
                      find "$ui" "$workspace" -type f -perm -u+x; } |
  LC_ALL=C sort | shasum -a 256 | cut -c1-12)

# melpazoid built from a copy of its own, whose Dockerfile installs them in
# a step after MELPA's packages (_requirements.el): a change of theirs
# doesn't redo them.
mkdir "$tmp/melpazoid"
cp -R "$MELPAZOID/Makefile" "$MELPAZOID/docker" "$MELPAZOID/melpazoid" "$tmp/melpazoid/"
after='RUN emacs --script $WORKSPACE/_requirements.el'
awk -v after="$after" '
  { print }
  $0 == after {
    print "COPY _agent-deps.el $WORKSPACE"
    print "RUN emacs --script $WORKSPACE/_agent-deps.el"
    found = 1
  }
  END { exit !found }' "$MELPAZOID/docker/Dockerfile" >"$tmp/melpazoid/docker/Dockerfile" ||
  { echo "melpazoid.sh: no '$after' in melpazoid's Dockerfile to install Agent UI and Agent workspace after" >&2; exit 2; }
# The copy's Dockerfile also gets Emacs's source from another mirror when
# mirrors.kernel.org fails: from GitHub's runners it often doesn't answer
# (curl giving up after 135 s) or breaks off, and tar then fails the image's
# build. Each mirror tried thrice, 20 s at most to connect. melpazoid's
# download changed: its own kept, said.
python3 - "$tmp/melpazoid/docker/Dockerfile" <<'EOF'
import sys
path = sys.argv[1]
old = 'curl -fsSL https://mirrors.kernel.org/gnu/emacs/emacs-${EMACS_VERSION}.tar.gz | tar -xz -C /tmp'
new = ('for mirror in https://mirrors.kernel.org/gnu https://ftpmirror.gnu.org https://ftp.gnu.org/gnu; do'
       ' curl -fsSL --connect-timeout 20 --retry 2 --retry-all-errors -o /tmp/emacs.tar.gz'
       ' "$mirror/emacs/emacs-${EMACS_VERSION}.tar.gz" && break; done'
       ' && tar -xzf /tmp/emacs.tar.gz -C /tmp')
with open(path, encoding='utf-8') as f:
    text = f.read()
if old in text:
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text.replace(old, new, 1))
else:
    print("melpazoid.sh: melpazoid's Dockerfile gets Emacs's source another way: its own kept", file=sys.stderr)
EOF
cat >"$tmp/melpazoid/_agent-deps.el" <<EOF
;; Agent UI, then Agent workspace, after MELPA's packages
;; (_requirements.el): their Package-Requires are there already.
(setq load-file-name nil)
(require 'package)
(add-to-list 'package-archives '("melpa" . "http://melpa.org/packages/"))
(package-initialize)
(setq package-install-upgrade-built-in t)
(message "Installing $ui and $workspace from their working copies ($hash)")
(dolist (pkg '("$ui" "$workspace"))
  (let ((tar (make-temp-file pkg nil ".tar")))
    (url-copy-file (format "http://$AGENT_UI_HOST:$PORT/%s.tar" pkg) tar t)
    (package-install-file tar)))
EOF

# melpazoid run as its Makefile runs it, its image's setup (_requirements.el)
# installing Agent UI's and Agent workspace's Package-Requires with the
# package's.
cat >"$tmp/run.py" <<EOF
import os, sys
from pathlib import Path
sys.path.insert(0, os.path.join(os.getcwd(), 'melpazoid'))
import melpazoid
written = melpazoid._write_requirements
def with_agent_deps(name, files):
    written(name, [*files, Path('$tmp/$ui/agent-ui.el'), Path('$tmp/$workspace/agent-workspace.el')])
melpazoid._write_requirements = with_agent_deps
# Its entry point: main() now (no arguments: RECIPE and LOCAL_REPO from the
# environment, as before), _main() in its older versions.
sys.argv = sys.argv[:1]
(getattr(melpazoid, 'main', None) or melpazoid._main)()
sys.exit(melpazoid._return_code())
EOF

(cd "$tmp" && exec python3 -m http.server "$PORT" --bind 0.0.0.0 >/dev/null 2>&1) &
server=$!
sleep 1

# PYTHONHASHSEED: melpazoid writes Package-Requires from a set, in another
# order each run otherwise, and Docker would redo MELPA's step each time.
# Its Docker through scripts/melpazoid-docker.sh: a failing build of its
# image shows Docker's output and is tried again (a DOCKER given, podman, is
# the one it runs).
docker=${DOCKER:-docker}
cd "$tmp/melpazoid"
LOCAL_REPO="$ROOT" RECIPE="$RECIPE" EXIST_OK=${EXIST_OK:-false} WARN_IS_ERROR=${WARN_IS_ERROR:-true} \
  MELPAZOID_DOCKER="$docker" DOCKER="$ROOT/scripts/melpazoid-docker.sh" \
  PYTHONHASHSEED=0 python3 "$tmp/run.py"
