#!/bin/sh

set -e
set -o pipefail

# Create .ssh folder if not exist
if [[ ! -d /home/atlantis/.ssh ]]; then
    mkdir -p /home/atlantis/.ssh
fi

# Create TF cache folder
mkdir -p /home/atlantis/data/.terraform.d/plugin-cache && chown atlantis:atlantis /home/atlantis/data/.terraform.d/plugin-cache

exec $@
