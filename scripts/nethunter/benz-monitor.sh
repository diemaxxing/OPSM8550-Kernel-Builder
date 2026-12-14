#!/system/bin/sh
set -eu

interface=wlan0
netdev="/sys/class/net/$interface"
mode_file=/sys/module/qca_cld3_qca6750/parameters/con_mode

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

usage() {
  printf 'Usage: %s {status|start FREQUENCY_MHZ|check FREQUENCY_MHZ|stop}\n' "${0##*/}" >&2
  exit 2
}

set_mode() {
  printf '%s\n' "$1" > "$mode_file" && [ "$(cat "$mode_file")" = "$1" ]
}

restore_mode() {
  result=$?
  trap - EXIT HUP INT TERM
  if ! set_mode 0; then
    fail 'Could not restore normal Wi-Fi. Check the driver mode before retrying.'
  fi
  printf 'Restored normal Wi-Fi mode.\n'
  exit "$result"
}

operation="${1:-}"
case "$operation" in
  status|stop) [ "$#" -eq 1 ] || usage ;;
  start|check)
    [ "$#" -eq 2 ] || usage
    case "$2" in
      [2-7][0-9][0-9][0-9]) frequency=$2 ;;
      *) usage ;;
    esac
    ;;
  *) usage ;;
esac

[ -r "$mode_file" ] || fail 'The Nord CE4 QCA6750 driver is unavailable.'
mode="$(cat "$mode_file")"
if [ "$operation" = status ]; then
  printf 'QCA6750 driver mode: %s (0 normal, 4 monitor)\n' "$mode"
  if [ -r "$netdev/type" ]; then
    printf '%s link type: %s\n' "$interface" "$(cat "$netdev/type")"
  fi
  exit 0
fi

[ "$(id -u)" -eq 0 ] && [ -w "$mode_file" ] ||
  fail 'Run this operation in a root Android shell.'

if [ "$operation" = stop ]; then
  case "$mode" in
    0) ;;
    4) set_mode 0 || fail 'Could not restore normal Wi-Fi.' ;;
    *) fail "Driver is in mode $mode. Expected normal or monitor mode." ;;
  esac
  printf 'Normal Wi-Fi mode is active.\n'
  exit 0
fi

[ "$mode" = 0 ] || fail "Driver is in mode $mode. Use stop before starting a new monitor session."
if [ "$operation" = check ]; then
  command -v timeout >/dev/null && command -v tcpdump >/dev/null ||
    fail 'The passive check requires timeout and tcpdump on the phone.'
fi

trap restore_mode EXIT
trap 'exit 1' HUP INT TERM
set_mode 4 || fail 'Could not switch the QCA6750 driver to monitor mode.'

link_type=''
for _ in 1 2 3 4 5; do
  if link_type="$(cat "$netdev/type" 2>/dev/null)" && [ "$link_type" = 803 ]; then
    break
  fi
  sleep 1
done
[ "$link_type" = 803 ] || fail "Radiotap mode did not appear on $interface."
ip link set dev "$interface" up
channel_file="$netdev/monitor_mode_channel"
[ -w "$channel_file" ] || fail 'The driver does not expose monitor channel selection.'
# The driver accepts a frequency in MHz followed by its 20 MHz width enum.
printf '%s 0\n' "$frequency" > "$channel_file"
printf '%s is in radiotap monitor mode. Requested frequency: %s MHz.\n' "$interface" "$frequency"

if [ "$operation" = check ]; then
  timeout 12 tcpdump -i "$interface" -p -c 1 -w /dev/null 'type mgt subtype beacon' ||
    fail "No beacon capture was confirmed at $frequency MHz."
else
  trap - EXIT HUP INT TERM
fi
