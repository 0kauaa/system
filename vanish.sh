#!/bin/bash

set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  printf 'Execute este script como root: sudo %s\n' "$0" >&2
  exit 1
fi

nixos-rebuild boot --flake /etc/nixos#0kauaa
nix-env --profile /nix/var/nix/profiles/system --delete-generations old
nix-store --gc
