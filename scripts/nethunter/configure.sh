#!/usr/bin/env bash
set -euo pipefail

kernel="${SOC:?}"
overlay="scripts/nethunter"
if [[ "${PROFILE_ID:?}" != sm7550-oneplus-nord-ce4-crdroid || "${KERNEL_BRANCH:?}" != 17.0 ||
      "$(make -s -C "$kernel" kernelversion)" != 5.15.* ]]; then
  echo '::error::This NetHunter configuration requires benz, crDroid 17.0 and Linux 5.15.'
  exit 1
fi

configs="${BUILD_CONFIGS:?} benz-nethunter.config"
cp "$overlay/benz-nethunter.config" "$kernel/arch/arm64/configs/"
if [[ "${NETHUNTER_USB_WIFI:-0}" == 1 ]]; then
  patch="$PWD/$overlay/ath9k-htc-stock-mac80211.patch"
  if git -C "$kernel" apply --check "$patch" 2>/dev/null; then
    git -C "$kernel" apply "$patch"
  elif git -C "$kernel" apply --reverse --check "$patch" 2>/dev/null; then
    echo '[nethunter] The ath9k_htc compatibility change is already present.'
  else
    echo '::error::The OTG compatibility patch needs review against the synced kernel.'
    exit 1
  fi
  cp "$overlay/benz-otg-wifi.config" "$kernel/arch/arm64/configs/"
  configs+=" benz-otg-wifi.config"
fi
echo "BUILD_CONFIGS=$configs" >> "${GITHUB_ENV:?}"
