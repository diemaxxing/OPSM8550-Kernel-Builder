#!/usr/bin/env bash
# Fetch the exact planned upstream revision; do not vendor the installer.
install_hybrid_mount() (
  set -euo pipefail
  [[ "$ENABLE_NOMOUNT" == 0 && "$ENABLE_ZEROMOUNT" == 0 ]]
  [[ "$HYBRID_MOUNT_COMMIT" =~ ^[0-9a-f]{40}$ ]]
  local checkout
  checkout="$(mktemp -d)"
  trap 'rm -rf "$checkout"' EXIT
  git -C "$checkout" init -q
  git -C "$checkout" fetch --depth=1 https://github.com/Hybrid-Mount/meta-hybrid_mount.git "$HYBRID_MOUNT_COMMIT"
  git -C "$checkout" checkout --detach FETCH_HEAD
  [[ "$(git -C "$checkout" rev-parse HEAD)" == "$HYBRID_MOUNT_COMMIT" ]]
  test -s "$checkout/module/vfs/src/hybridmount.c"
  sh "$checkout/module/vfs/setup.sh"
  test -s fs/hybridmount/hybridmount.c
  grep -Fq 'obj-$(CONFIG_HYBRIDMOUNT) += hybridmount/' fs/Makefile
  grep -Fq 'source "fs/hybridmount/Kconfig"' fs/Kconfig
  printf 'commit=%s\n' "$HYBRID_MOUNT_COMMIT" > hybrid-mount-source-proof.txt
)

verify_hybrid_mount() {
  local mode="$1" nm symbols
  nm="$(_resolve_nm_tool)"
  test -s out/fs/hybridmount/hybridmount.o
  if [[ "$mode" == linked ]]; then
    symbols="$("$nm" --defined-only out/vmlinux | awk '$NF ~ /^(hybridmount_|hm_)/ {if (++n <= 20) print $NF}')" || return 1
  else
    symbols="$("$nm" --defined-only out/fs/hybridmount/hybridmount.o | awk '$NF ~ /^(hybridmount_|hm_)/ {print $NF}')"
  fi
  [[ -n "$symbols" ]] || { echo '::error::Hybrid Mount symbols missing'; return 1; }
  printf 'commit=%s\nverification=%s\n%s\n' "$HYBRID_MOUNT_COMMIT" "$mode" "$symbols" > hybrid-mount-proof.txt
}
