Here is a setup with one script, one templated service, and three timers. All jobs share one lock file, so they run one at a time. That also protects rclone's config file, which rclone rewrites when it refreshes the Proton session token, from concurrent writes.

**1. The script: `~/.local/bin/proton-sync.sh`**

```bash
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
```

```bash
chmod +x ~/.local/bin/proton-sync.sh
```

**2. The service (one template for all jobs): `~/.config/systemd/user/proton-sync@.service`**

```ini
[Unit]
Description=Proton Drive sync job: %i

[Service]
Type=oneshot
ExecStart=%h/.local/bin/proton-sync.sh %i
```

**3. The timers (in `~/.config/systemd/user/`)**

`proton-sync-share.timer`
```ini
[Unit]
Description=Proton sync: share

[Timer]
OnBootSec=2min
OnUnitActiveSec=10min
Unit=proton-sync@share.service

[Install]
WantedBy=timers.target
```

`proton-sync-phone.timer`
```ini
[Unit]
Description=Proton sync: phone uploads

[Timer]
OnBootSec=3min
OnUnitActiveSec=10min
Unit=proton-sync@phone.service

[Install]
WantedBy=timers.target
```

`proton-sync-backup.timer`
```ini
[Unit]
Description=Proton sync: daily backup

[Timer]
OnCalendar=*-*-* 02:30:00
Persistent=true
RandomizedDelaySec=15min
Unit=proton-sync@backup.service

[Install]
WantedBy=timers.target
```

`Persistent=true` makes the backup run after boot if the PC was off at 02:30.

**4. Test first, then enable**

```bash
# Dry runs: nothing is changed
~/.local/bin/proton-sync.sh share --dry-run
~/.local/bin/proton-sync.sh phone --dry-run
~/.local/bin/proton-sync.sh backup --dry-run
tail ~/.local/state/proton-sync/proton-sync.log

# Enable
systemctl --user daemon-reload
systemctl --user enable --now proton-sync-{share,phone,backup}.timer

# Optional: keep timers running when you're not logged in
loginctl enable-linger "$USER"

# Check
systemctl --user list-timers 'proton-sync*'
journalctl --user -u 'proton-sync@*' -n 50
```

**Notes**
- **Paths and names:** `Share`, `FromPhone`, `PhoneUploads` and `Documents` are the placeholders from my earlier layout. Change them in the script to match your real folders.
- **Encrypted rclone config:** If you protect your rclone config with a password, the timers can't prompt for it. You'd need to supply it non-interactively (e.g. `RCLONE_PASSWORD_COMMAND`), or leave the config unencrypted with strict file permissions.
- **Session expiry:** If Proton asks for a fresh login or 2FA, the jobs will start failing. Check the log occasionally, or add `OnFailure=` to the service to send yourself a notification.
- **Archive growth:** `Backup/_archive/` grows over time. Delete old dated folders now and then, or run a periodic `rclone purge` on the ones you no longer need.