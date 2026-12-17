#!/usr/bin/env bash
set -euo pipefail
sudo apt update
sudo apt install -y git ansible gh
gh auth login -p ssh -w          # browser/device-code login, uploads SSH key (generated if not present) to GitHub account
gh repo clone matfroeh/ln-idp-config ~/projects/my_projects/automation/ln-idp-config
cd ~/projects/my_projects/automation/ln-idp-config
ansible-playbook main.yml -K