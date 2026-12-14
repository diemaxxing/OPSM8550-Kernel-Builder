"""Verify passive 802.11 beacon reception on the Nord CE4 over USB ADB."""

import argparse
from collections import Counter
import shlex
import struct
import subprocess


CAPTURE = """
set -eu
exec 2>/dev/null
helper=/data/local/tmp/benz-monitor.sh
sh "$helper" start "$1" >&2
restore() {
    result=$?
    trap - EXIT HUP INT TERM
    sh "$helper" stop >&2 || exit 1
    exit "$result"
}
trap restore EXIT
trap 'exit 1' HUP INT TERM
timeout 15 tcpdump -i wlan0 -p -c 5 -s 96 -w - 'type mgt subtype beacon'
"""


def beacon_frequency(frame):
    """Read the radiotap channel and confirm the captured frame is a beacon."""
    if len(frame) < 8 or frame[0] != 0:
        raise ValueError("Missing radiotap header")
    header_size, present = struct.unpack_from("<HI", frame, 2)
    if len(frame) < header_size + 36:
        raise ValueError("Incomplete 802.11 beacon header")
    frame_control = struct.unpack_from("<H", frame, header_size)[0]
    if frame_control & 0x00FC != 0x0080:
        raise ValueError(f"Unexpected 802.11 frame control {frame_control:#06x}")
    if not present & (1 << 3):
        raise ValueError("Radiotap channel field is absent")

    offset = 8
    bitmap = present
    while bitmap & (1 << 31):
        if offset + 4 > header_size:
            raise ValueError("Incomplete radiotap presence bitmap")
        bitmap = struct.unpack_from("<I", frame, offset)[0]
        offset += 4
    if present & 1:  # TSFT
        offset = (offset + 7) // 8 * 8 + 8
    if present & (1 << 1):  # Flags
        offset += 1
    if present & (1 << 2):  # Rate
        offset += 1
    offset = (offset + 1) // 2 * 2
    if offset + 4 > header_size:
        raise ValueError("Incomplete radiotap channel field")
    return struct.unpack_from("<H", frame, offset)[0]


def capture_frequencies(pcap):
    byte_order = {
        b"\xd4\xc3\xb2\xa1": "<", b"\x4d\x3c\xb2\xa1": "<",
        b"\xa1\xb2\xc3\xd4": ">", b"\xa1\xb2\x3c\x4d": ">",
    }.get(pcap[:4])
    if byte_order is None or len(pcap) < 24:
        raise ValueError("Missing pcap header")
    link_type = struct.unpack_from(byte_order + "I", pcap, 20)[0] & 0xFFFF
    if link_type != 127:
        raise ValueError(f"Expected 802.11 radiotap link type, got {link_type}")

    frequencies = Counter()
    offset = 24
    while offset < len(pcap):
        if len(pcap) - offset < 16:
            raise ValueError("Incomplete pcap packet header")
        captured_size = struct.unpack_from(byte_order + "I", pcap, offset + 8)[0]
        offset += 16
        end = offset + captured_size
        if end > len(pcap):
            raise ValueError("Incomplete pcap packet")
        frequencies[beacon_frequency(pcap[offset:end])] += 1
        offset = end
    return frequencies


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serial", help="ADB serial when multiple devices are connected")
    parser.add_argument("--frequency", type=int, default=2412, help="Requested frequency in MHz")
    args = parser.parse_args()

    adb = ["adb"]
    if args.serial:
        adb.extend(("-s", args.serial))
    result = subprocess.run(
        [*adb, "exec-out", f"sh -c {shlex.quote(CAPTURE)} -- {args.frequency}"],
        stdout=subprocess.PIPE,
        check=True,
    )
    mode = subprocess.check_output(
        [*adb, "shell", "cat", "/sys/module/qca_cld3_qca6750/parameters/con_mode"],
        text=True,
    ).strip()
    if mode != "0":
        raise SystemExit(f"Normal Wi-Fi restoration could not be confirmed. Driver mode: {mode}")
    frequencies = capture_frequencies(result.stdout)
    print("Received 802.11 beacons by radiotap frequency:", dict(sorted(frequencies.items())))
    if frequencies != Counter({args.frequency: 5}):
        raise SystemExit("Capture did not confirm five beacons on the requested frequency.")
    print("Confirmed normal Wi-Fi driver mode after capture.")


if __name__ == "__main__":
    main()
