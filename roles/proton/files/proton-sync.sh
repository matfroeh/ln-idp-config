#!/usr/bin/env bash
set -euo pipefail

REMOTE="ProtonDrive"
LOCK="${XDG_RUNTIME_DIR:-/tmp}/proton-sync.lock"
LOGDIR="$HOME/.local/state/proton-sync"
LOG="$LOGDIR/proton-sync.log"
mkdir -p "$LOGDIR"

job="${1:?usage: proton-sync.sh share|phone|backup [--dry-run]}"
extra=("${@:2}")

# Refuse to run a mirroring job if the local source is missing or empty
# (unmounted disk, wrong path, ...), so it can't wipe the remote.
require_source() {
  [ -d "$1" ] && [ -n "$(ls -A "$1")" ] || {
    echo "Source $1 missing or empty, aborting" | tee -a "$LOG" >&2
    exit 1
  }
}

rc() { rclone "$@" --log-file "$LOG" --log-level INFO "${extra[@]}"; }

# Wait up to 15 min for a running job to finish, then give up
exec 9>"$LOCK"
flock -w 900 9 || { echo "Another sync is still running" >&2; exit 1; }

case "$job" in
  share)   # 1. PC -> Proton, PC is master
    require_source "$HOME/Share"
    rc sync "$HOME/Share" "$REMOTE:Share" --max-delete 50
    ;;
  phone)   # 2. Proton -> PC, never deletes local files
    mkdir -p "$HOME/FromPhone"
    rc copy "$REMOTE:PhoneUploads" "$HOME/FromPhone"
    ;;
  backup)  # 3. PC -> Proton, old/deleted files kept in a dated archive
    require_source "$HOME/Documents"
    rc sync "$HOME/Documents" "$REMOTE:Backup/Documents" \
       --backup-dir "$REMOTE:Backup/_archive/$(date +%F)"
    ;;
  *) echo "Unknown job: $job" >&2; exit 2 ;;
esac

