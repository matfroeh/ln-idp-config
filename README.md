# ln-idp-config

> [!WARNING]
> **This is my personal setup, tailored to one particular laptop and user. Don't run it unchanged on your machine.**
>
> In particular, the `cpu_fix` role **permanently takes CPU threads 10 and 11 offline** to work around a faulty core in my laptop. On any other machine this disables healthy hardware, or fails if there are fewer than 12 threads.
>
> `bootstrap.sh` runs every role, including this one. To reuse the playbook, clone it, adjust the [settings](group_vars/all/main.yml) and skip the fix:
>
> ```bash
> ansible-playbook main.yml -K --skip-tags cpu_fix
> ```

Ansible playbook that sets up a freshly installed Ubuntu laptop: system fixes, firewall, development tools, desktop apps, shell and the Proton suite. It runs locally on the machine being configured.

Developed for Ubuntu 26.04 on a Lenovo IdeaPad Slim 3 (amd64).

## Before you run it

Check these, especially on different hardware or for a different user.

**Settings** in [group_vars/all/main.yml](group_vars/all/main.yml):

| Variable | Purpose | Default |
| --- | --- | --- |
| `default_user` | User to configure | `mat` |
| `lan_subnet` | Network allowed through the firewall | `192.168.0.0/24` |
| `ufw_allow_ssh_from_lan` | Allow SSH from the LAN | `true` |
| `wlan_interface` | Wi-Fi interface, see `ip link` | `wlp2s0` |
| `git_user_name`, `git_user_email`, `git_editor` | Git configuration | |
| `powerlevel10k_version` | Zsh theme version | |
| `nodejs_major_version` | Node.js release line from NodeSource | `24` |
| `android_sdk_dir`, `android_sdk_packages`, `android_cmdline_tools_*` | Android SDK location, packages and installer, matching what Tauri expects | |
| `proton_vpn_deb_dl` | Proton VPN repository package | |
| `proton_sync_enabled` | Enable the Proton Drive sync timers | `false` |

**Licences:** the `basic_packages` role accepts the [Android SDK terms](https://developer.android.com/studio/terms) for you. It downloads several GB for the Tauri tools.

**Hardware-specific parts:**

- Skip the `cpu_fix` role on any other machine, see the warning above.
- The `pre_config` role requires an active Wi-Fi connection on `wlan_interface`.

## Quick start

You need a user with `sudo` rights, an internet connection and a GitHub account.

Copy [bootstrap.sh](bootstrap.sh) to the new machine and run it:

```bash
bash bootstrap.sh
```

It installs Git, Ansible and the GitHub CLI, logs you in to GitHub (setting up an SSH key), clones this repository to `~/projects/my_projects/automation/ln-idp-config` and runs the playbook. You are asked for your `sudo` password (`BECOME password`).

The script runs the playbook with the committed settings and all roles. To change settings or skip a role first, clone the repository yourself and run:

```bash
ansible-playbook main.yml -K
```

## Running parts of the playbook

Each role has a tag of the same name.

```bash
ansible-playbook main.yml -K --tags proton            # one role
ansible-playbook main.yml -K --tags "basic_packages,user_packages"
ansible-playbook main.yml -K --skip-tags cpu_fix      # all but one
```

## What gets configured

Roles run in this order.

| Role | What it does |
| --- | --- |
| `cpu_fix` | Takes the faulty core offline at boot and installs a suspend/resume workaround |
| `pre_config` | Sets the Wi-Fi MTU to 1420 (works around an MTU black hole at the current provider). Enables `ufw`: incoming denied except HTTP (and optionally SSH) from the LAN |
| `basic_packages` | Git, Git LFS, Python tooling, build tools, `curl`, `jq`, `vim` and other CLI tools; VS Code; Docker, and adds the user to the `docker` group; Tauri development tools: Node.js, Rust, Java and the Android SDK |
| `user_packages` | Brave, VLC, codecs, Nomacs (as default image viewer) |
| `user_config` | Git settings, Zsh with Oh My Zsh and Powerlevel10k, Meslo Nerd Font, aliases and shell settings; makes Zsh the default shell |
| `proton` | Proton VPN, Proton Pass CLI, rclone, Proton Drive sync script and systemd user units |

## Manual steps afterwards

1. **Log out and back in**, so the new default shell and `docker` group apply.
2. **Terminal font:** select *MesloLGS NF* in your terminal settings.
3. **Sign in** to Proton VPN, Proton Pass CLI (`pass-cli login`) and Brave sync.
4. **Set up Proton Drive sync**, see below.

## Proton Drive sync

The jobs use [rclone](https://rclone.org) and share a lock, so only one runs at a time.

| Job | Direction | Schedule | Deletes files? |
| --- | --- | --- | --- |
| `share` | `~/Share` → `ProtonDrive:Share` | Every 10 minutes | Yes, on the remote (at most 50 per run) |
| `phone` | `ProtonDrive:PhoneUploads` → `~/FromPhone` | Every 10 minutes | No |
| `backup` | `~/Documents` → `ProtonDrive:Backup/Documents` | Daily at 02:30, or after the next boot if missed | Moves them to `Backup/_archive/<date>` |

The timers are off by default. To turn them on:

1. Create an rclone remote named `ProtonDrive` with `rclone config`. The timers cannot type a password, so an encrypted rclone config needs `RCLONE_PASSWORD_COMMAND`.
2. Make sure `~/Share` and `~/Documents` contain your files. `share` makes the remote match the local folder, so a nearly empty folder deletes remote files.
3. Dry-run each job and check the log for unexpected deletions:

   ```bash
   for j in share phone backup; do ~/.local/bin/proton-sync.sh $j --dry-run; done
   tail -n 50 ~/.local/state/proton-sync/proton-sync.log
   ```

4. Set `proton_sync_enabled: true` and run `ansible-playbook main.yml -K --tags proton`. This also enables lingering, so the timers run while you are logged out.

Check on the jobs with:

```bash
systemctl --user list-timers 'proton-sync*'
journalctl --user -u 'proton-sync@*' -n 50
```

If Proton asks for a new login or 2FA code, the jobs fail until you run `rclone config reconnect ProtonDrive:`. The archive under `Backup/_archive` is never pruned automatically.

## Repository layout

```text
main.yml           Playbook: one play per role
bootstrap.sh       First-run setup on a new machine
inventory.ini      localhost only
group_vars/all/    Settings
roles/             One directory per role
CONFIG-NOTES.md    Notes on the original manual setup
```

The `secrets/` directory is ignored by Git.
