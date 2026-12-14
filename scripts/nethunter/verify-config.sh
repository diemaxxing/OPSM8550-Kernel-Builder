#!/usr/bin/env bash
set -euo pipefail

configs=(scripts/nethunter/benz-nethunter.config)
if [[ "${NETHUNTER_USB_WIFI:-0}" == 1 ]]; then
  configs+=(scripts/nethunter/benz-otg-wifi.config)
fi
settings="$(grep -hE '^CONFIG_|^# CONFIG_' "${configs[@]}")"
proof="${SOC:?}/nethunter-config.txt"
: > "$proof"
while IFS= read -r setting; do
  if ! grep -Fx "$setting" "$SOC/out/.config" >> "$proof"; then
    echo "::error::The generated kernel configuration did not retain $setting."
    exit 1
  fi
done <<< "$settings"

{
  echo '### NetHunter configuration'
  printf '\n```text\n'
  cat "$proof"
  printf '```\n'
} >> "${GITHUB_STEP_SUMMARY:?}"
