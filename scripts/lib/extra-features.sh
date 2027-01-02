#!/usr/bin/env bash
feature_patch() {
  local p="$1"
  if patch -p1 -R --dry-run --batch --fuzz=0 < "$p" >/dev/null 2>&1; then
    echo "[features] Already applied: $p"
  else
    patch -p1 --forward --batch --dry-run --fuzz=0 < "$p" && patch -p1 --forward --batch --fuzz=0 < "$p"
  fi
}
extra_features_prepare() {
  local d="$SCRIPT_DIR/patches/features" p tmp setup
  for p in DROIDSPACES NTSYNC USB_ARSENAL; do
    local var="ENABLE_$p"
    case "${!var:-false}" in true|false) ;; *) return 1;; esac
  done
  [[ $(make -s kernelversion) == 5.15.* ]] || { echo 'Unsupported feature patch family'; return 1; }
  if [[ ! -d security/baseband-guard ]]; then
    tmp=$(mktemp -d)
    mkdir "$tmp/platform"
    ln -s "$PWD" "$tmp/platform/common"
    setup="$tmp/setup.sh"
    curl -fsSL --retry 5 https://raw.githubusercontent.com/vc-teahouse/Baseband-guard/main/setup.sh -o "$setup"
    (cd "$tmp/platform" && bash "$setup" main)
    # Keep checkout if installer uses symlinks into it.
  fi
  sed -i '/^config LSM$/,/^help$/{ /^[[:space:]]*default/ { /baseband_guard/! s/selinux/selinux,baseband_guard/ } }' security/Kconfig
  [[ -d security/baseband-guard ]] || { echo "::error::Baseband Guard installer did not create source directory"; return 1; }
  grep -q baseband_guard security/Kconfig
  feature_patch "$d/gki_ptrace.patch"
  feature_patch "$d/unicode_bypass_fix_6.1-.patch"
  if [[ ${ENABLE_NTSYNC:-false} == true ]] ; then
    if [[ ! -f drivers/misc/ntsync.c ]]; then
      feature_patch "$d/ntsync/ntsync_compat_android13-5.15.patch"
      feature_patch "$d/ntsync/ntsync_base.patch"
    fi
    test -f include/uapi/linux/ntsync.h
    grep -q "^config NTSYNC$" drivers/misc/Kconfig
    grep -q "CONFIG_NTSYNC" drivers/misc/Makefile
  fi
  if [[ ${ENABLE_DROIDSPACES:-false} == true ]]; then
    feature_patch "$d/droidspaces/fix_sysvipc_kabi_1_2_3.patch"
    feature_patch "$d/droidspaces/fix_anon_dev_order_5.15.patch"
    if grep -qx CONFIG_POSIX_MQUEUE=y arch/arm64/configs/gki_defconfig; then
      sed -i 's/FS_USERNS_MOUNT | FS_ANON_DEV_HIGH,/FS_USERNS_MOUNT,/' ipc/mqueue.c
    fi
    if grep -qx CONFIG_DEVTMPFS=y arch/arm64/configs/gki_defconfig; then
      sed -i '/^\t\.fs_flags = FS_ANON_DEV_HIGH,$/d' drivers/base/devtmpfs.c
    fi
    feature_patch "$d/droidspaces/0001-Return-ghost-task-if-task-is-null-and-is-requested-b.patch"
  fi
  if [[ ${ENABLE_USB_ARSENAL:-false} == true ]]; then
    for p in "$d"/usb-arsenal/5.15/*.patch; do feature_patch "$p"; done
  fi
}
extra_features_config() {
  local action="$1" config="$2" d="$SCRIPT_DIR/patches/features" line key val f lsm
  local -a fragments=(networking-config.fragment enable-cifs-configs.fragment btf.fragment)
  local -a required=(BBG SECURITY NET INET IPV6 NETFILTER NETFILTER_ADVANCED NETFILTER_XTABLES NF_CONNTRACK NF_NAT IP_NF_IPTABLES IP6_NF_IPTABLES NET_SCHED NET_CLS_ACT BPF BPF_SYSCALL BPF_JIT DEBUG_INFO DEBUG_INFO_BTF FUSE_FS FUSE_BPF)
  [[ ${ENABLE_DROIDSPACES:-false} != true ]] || { fragments+=(droidspaces_defconfig.fragment droidspaces-ipc.fragment); required+=(NAMESPACES); }
  [[ ${ENABLE_NTSYNC:-false} != true ]] || required+=(NTSYNC)
  [[ ${ENABLE_USB_ARSENAL:-false} != true ]] || fragments+=(usb-arsenal/usb-arsenal.fragment)
  for f in "${fragments[@]}"; do
    while IFS= read -r line; do
      [[ $line =~ ^CONFIG_([A-Z0-9_]+)=(.*)$ ]] || continue
      key=${BASH_REMATCH[1]}; val=${BASH_REMATCH[2]%% #*}
      [[ $line != *nocheck:* ]] || continue
      if [[ $val == y ]]; then required+=("$key"); elif [[ $action == apply ]]; then
        if [[ $val == \"*\" ]]; then scripts/config --file "$config" --set-str "$key" "${val:1:-1}"; else scripts/config --file "$config" --set-val "$key" "$val"; fi
      fi
    done < "$d/$f"
  done
  if [[ $action == apply ]]; then
    command -v pahole >/dev/null || { echo "::error::pahole is required for BTF"; return 1; }
    scripts/config --file "$config" -d DEBUG_INFO_NONE -d DEBUG_INFO_REDUCED -d DEBUG_INFO_SPLIT
    for key in BIC CUBIC HTCP HYBLA VEGAS VENO WESTWOOD DCTCP CDG RENO; do
      scripts/config --file "$config" -d "DEFAULT_$key"
    done
    lsm=$(sed -n 's/^CONFIG_LSM="\(.*\)"$/\1/p' "$config")
    [[ $lsm == *baseband_guard* ]] || scripts/config --file "$config" --set-str LSM "${lsm:+$lsm,}baseband_guard"
  fi
  for key in "${required[@]}"; do
    if [[ $action == apply ]]; then scripts/config --file "$config" -e "$key"; else
      grep -Fxq "CONFIG_$key=y" "$config" || { echo "::error::Required CONFIG_$key missing"; return 1; }
    fi
  done
  if [[ $action == verify ]]; then
    grep -Fxq 'CONFIG_DEFAULT_TCP_CONG="bbr"' "$config" || { echo "::error::BBR default not retained"; return 1; }
    grep -E '^CONFIG_LSM=".*baseband_guard' "$config" >/dev/null; fi
}
