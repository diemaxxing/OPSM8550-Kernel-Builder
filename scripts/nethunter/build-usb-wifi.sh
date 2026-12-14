#!/usr/bin/env bash
set -euo pipefail

cd "${SOC:?}"
export ARCH=arm64
export PATH="${GITHUB_WORKSPACE:?}/toolchains/${CLANG_VERSION:?}/bin:$PATH"
export CCACHE_DIR="${GITHUB_WORKSPACE}/.ccache"
export SOURCE_DATE_EPOCH
SOURCE_DATE_EPOCH="$(git show -s --format=%ct "${KERNEL_COMMIT:?}")"
export KBUILD_BUILD_TIMESTAMP
KBUILD_BUILD_TIMESTAMP="$(date -u -d "@$SOURCE_DATE_EPOCH" '+%Y-%m-%d %H:%M:%S UTC')"
export KBUILD_BUILD_USER=opskernel KBUILD_BUILD_HOST=github-actions
read -r -a device_flags <<< "${KERNEL_MAKE_FLAGS:?}"
make_args=(O=out LLVM=1 LLVM_IAS=1 'CC=ccache clang' 'HOSTCC=ccache clang' "${device_flags[@]}")

# Use the same build tree for symbol CRCs and the signing key. Build the two
# base Wi-Fi modules for modpost, but package only the additional USB drivers.
usb_modules=(
  drivers/net/wireless/ath/ath.ko
  drivers/net/wireless/ath/ath9k/ath9k_hw.ko
  drivers/net/wireless/ath/ath9k/ath9k_common.ko
  drivers/net/wireless/ath/ath9k/ath9k_htc.ko
  drivers/net/wireless/realtek/rtl8xxxu/rtl8xxxu.ko
)
module_targets=(net/wireless/cfg80211.ko net/mac80211/mac80211.ko "${usb_modules[@]}")
if grep -Fxq 'CONFIG_LTO_CLANG=y' out/.config; then
  # This kernel's single-module target only requests .o and .mod, while
  # modpost reads the native .lto.o files. Request those in the same build
  # so Kbuild finishes them before resolving cross-module symbols.
  module_targets+=("${module_targets[@]/%.ko/.lto.o}")
fi
test -s out/vmlinux.symvers
make -j"$(nproc)" "${make_args[@]}" "${module_targets[@]}"
make "${make_args[@]}" scripts
test -x out/scripts/sign-file
test -s out/certs/signing_key.pem
test -s out/certs/signing_key.x509
sig_hash="$(sed -n 's/^CONFIG_MODULE_SIG_HASH="\([^"]*\)"$/\1/p' out/.config)"
kernel_release="$(make -s "${make_args[@]}" kernelrelease)"

usb_work_dir="$(mktemp -d "${RUNNER_TEMP:-/tmp}/benz-usb.XXXXXX")"
asset_dir="$usb_work_dir/usb-wifi-modules"
mkdir -p "$asset_dir"
printf '%s\n' "$kernel_release" > "$asset_dir/kernelrelease.txt"
: > "$asset_dir/modules.load"
stage_module() {
  local module="$1" output
  output="$asset_dir/${module##*/}"
  cp "$module" "$output"
  llvm-strip --strip-debug "$output"
  out/scripts/sign-file "${sig_hash:?}" out/certs/signing_key.pem out/certs/signing_key.x509 "$output"
  if [[ "$(modinfo -F vermagic "$output")" != "$kernel_release "* || -z "$(modinfo -F signer "$output")" ]]; then
    echo "::error::The module release or signature could not be verified for ${module##*/}."
    exit 1
  fi
  printf '%s\n' "${module##*/}" >> "$asset_dir/modules.load"
}
for module in "${usb_modules[@]}"; do
  stage_module "out/$module"
done

build_rtw88=0
build_8188eu=0
case "${NETHUNTER_COMMUNITY_USB_DRIVER:-None}" in
  None) ;;
  "rtw88 (RTL8812BU / RTL8822BU)") build_rtw88=1 ;;
  "8188eu (TL-WN722N v2/v3)") build_8188eu=1 ;;
  "Both community drivers") build_rtw88=1; build_8188eu=1 ;;
  *) echo '::error::Unknown community USB driver selection.'; exit 1 ;;
esac

fetch_driver() {
  local repository="$1" revision="$2" checksum="$3" destination="$4" archive
  archive="$destination.tar.gz"
  mkdir -p "$destination"
  curl -fsSL --retry 3 "https://codeload.github.com/$repository/tar.gz/$revision" -o "$archive"
  printf '%s  %s\n' "$checksum" "$archive" | sha256sum -c -
  tar -xzf "$archive" -C "$destination" --strip-components=1
  printf '%s %s %s\n' "$repository" "$revision" "$checksum" >> "$asset_dir/community-sources.txt"
}

if (( build_rtw88 || build_8188eu )); then
  # External modpost reads the exports and CRCs from the matching in-tree build,
  # including the cfg80211 and mac80211 modules built above.
  test -s out/Module.symvers
  : > "$asset_dir/community-sources.txt"
fi

if (( build_rtw88 )); then
  rtw88_dir="$usb_work_dir/rtw88"
  fetch_driver lwfinger/rtw88 f1dd7c3a5b87478ab23c3dbb1f8f0d6b82f3f71c \
    88077509c6f3f62eaba62d2dd3c9abce188092d538e3e7734edee87ba20d00e3 "$rtw88_dir"
  cat > "$rtw88_dir/Kbuild" <<'KBUILD'
include $(src)/Makefile
obj-m := $(filter rtw_core.o rtw_usb.o rtw_8822b.o rtw_8822bu.o,$(obj-m))
KBUILD
  make -j"$(nproc)" "${make_args[@]}" "M=$rtw88_dir" modules
  for module in rtw_core rtw_usb rtw_8822b rtw_8822bu; do
    stage_module "$rtw88_dir/$module.ko"
  done
fi

if (( build_8188eu )); then
  rtl8188eu_dir="$usb_work_dir/rtl8188eus"
  fetch_driver aircrack-ng/rtl8188eus af3bf004458f76b7aec33e9ba552cd382ed1f5c3 \
    7789a8d6e5f212e31a92bee1c9da41ceab1173e910503591d02762a0e95e7349 "$rtl8188eu_dir"
  make -j"$(nproc)" "${make_args[@]}" "M=$rtl8188eu_dir" \
    CONFIG_RTL8188EU=m CONFIG_PLATFORM_I386_PC=n CONFIG_PLATFORM_ARM64_RPI=y modules
  stage_module "$rtl8188eu_dir/8188eu.ko"
fi

(
  cd "$asset_dir"
  if ! modinfo -F alias rtl8xxxu.ko | grep -i '^usb:v2357p0109' >/dev/null; then
    echo '::error::rtl8xxxu is missing the USB ID for the detected TP-Link TL-WN823N.'
    exit 1
  fi
  if ! modinfo -F firmware rtl8xxxu.ko | grep -Fx 'rtlwifi/rtl8192eu_nic.bin' >/dev/null; then
    echo '::error::rtl8xxxu no longer declares the packaged RTL8192EU firmware.'
    exit 1
  fi
  if (( build_rtw88 )) && ! modinfo -F alias rtw_8822bu.ko | grep -i '^usb:v0bdapb812' >/dev/null; then
    echo '::error::The rtw88 module is missing USB ID 0bda:b812.'
    exit 1
  fi
  if (( build_8188eu )) && ! modinfo -F alias 8188eu.ko | grep -i '^usb:v2357p010c' >/dev/null; then
    echo '::error::The 8188eu module is missing USB ID 2357:010c.'
    exit 1
  fi
  modinfo ./*.ko > module-info.txt
  firmware_base='https://gitlab.com/kernel-firmware/linux-firmware/-/raw/4ee5122b3f58e4c07951746c4425e2f4f42e860f'
  mkdir -p firmware/rtlwifi
  curl -fsSL --retry 3 "$firmware_base/rtlwifi/rtl8192eu_nic.bin" -o firmware/rtlwifi/rtl8192eu_nic.bin
  curl -fsSL --retry 3 "$firmware_base/LICENCE.rtlwifi_firmware.txt" -o firmware/LICENCE.rtlwifi_firmware.txt
  sha256sum -c <<'CHECKSUMS'
b15bc955fba2fc3abc093affe62c9f7284a0b84d4f13f8ce55366488dc9aad8b  firmware/rtlwifi/rtl8192eu_nic.bin
a61351665b4f264f6c631364f85b907d8f8f41f8b369533ef4021765f9f3b62e  firmware/LICENCE.rtlwifi_firmware.txt
CHECKSUMS
  firmware_files=(firmware/rtlwifi/rtl8192eu_nic.bin firmware/LICENCE.rtlwifi_firmware.txt)
  if (( build_rtw88 )); then
    mkdir -p firmware/rtw88
    curl -fsSL --retry 3 "$firmware_base/rtw88/rtw8822b_fw.bin" -o firmware/rtw88/rtw8822b_fw.bin
    printf '%s  %s\n' a72da690597bfa99d8eb6fc2ab090d18d8ad92ac2befd35db1c9e3662d8d8418 \
      firmware/rtw88/rtw8822b_fw.bin | sha256sum -c -
    firmware_files+=(firmware/rtw88/rtw8822b_fw.bin)
  fi
  metadata=(kernelrelease.txt module-info.txt modules.load)
  if (( build_rtw88 || build_8188eu )); then
    metadata+=(community-sources.txt)
  fi
  sha256sum ./*.ko "${metadata[@]}" "${firmware_files[@]}" > SHA256SUMS
)
mv -T "$asset_dir" "$GITHUB_WORKSPACE/release-assets/usb-wifi-modules"
