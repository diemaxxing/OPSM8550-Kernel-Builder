# NetHunter kernel for the OnePlus Nord CE4

Run **Build NetHunter Kernel (Nord CE4)** in GitHub Actions. The
`ubuntu-24.04` job builds the kernel for `benz` on crDroid `17.0` and produces
the AnyKernel3 ZIP for your phone.

- **Patch/config validation only** checks the local compatibility patch, merged
  kernel settings and the shared root integration. Pushes to `main` that change
  the pipeline or patch files run this mode with the USB Wi-Fi configuration.
- **Full build (artifact only)** uploads the device-checked ZIP and build
  metadata. Each root preset or batch member gets its own runner and artifact.
- **USB Wi-Fi** additionally compiles matching Atheros `ath9k_htc` and Realtek
  `rtl8xxxu` modules. They are signed using the key generated for that kernel
  build and placed in the `usb-wifi-modules` artifact directory with their
  load order, firmware and USB ID metadata. The bundle includes the
  RTL8192EU firmware and its license for the TP-Link TL-WN823N. Keep the
  directory with its matching kernel ZIP. See the [adapter inventory](usb-adapters.md).
- **Community USB driver** adds the pinned `rtw88` backport for
  `0bda:b812`, the pinned `8188eu` module for `2357:010c`, or both. It
  automatically includes the standard USB Wi-Fi modules. A full build checks
  the new modules' USB aliases, signatures and kernel release, and includes
  the `rtw88` firmware when selected. The modules use the same build tree
  and signing key as the kernel in the ZIP.

All root presets and both root batches use the same resolver, patch pins and
packager as the main builder. The workflow and device-specific files are
separate from the upstream build scripts. After syncing the fork, the next run
uses the synced integration logic and pins the crDroid sources for all jobs in
the run. If the OTG compatibility patch stops applying or a required Kconfig
setting is dropped, the validation job reports the failed check before an
artifact can be published.

The overlay compiles in USB HID, mass storage, RNDIS and Bluetooth support.
The optional OTG modules use the ROM's `cfg80211` and `mac80211` and require
compatible USB hardware, an appropriate firmware file and Android-side module
loading. The artifact includes the exact module aliases and firmware names from
`modinfo`. USB Wi-Fi module load, monitor mode and injection still require
verification on the phone. The community drivers are experimental on
crDroid 17.0. A failed USB module build still leaves the completed AnyKernel3
ZIP available as an artifact.

## Internal Wi-Fi monitor mode

The existing crDroid 17.0 QCA6750 driver captured an 802.11 beacon with
radiotap headers at 2412 MHz on the Nord CE4. The build artifact includes
`benz-monitor.sh`, which also works with the existing crDroid driver.
Monitor mode temporarily interrupts normal Wi-Fi. Use USB ADB to manage it.

From the builder checkout, copy the helper to the phone. A root ADB shell can
run the script directly if the device already grants root to ADB.

```sh
adb push scripts/nethunter/benz-monitor.sh /data/local/tmp/benz-monitor.sh
adb shell su -c 'sh /data/local/tmp/benz-monitor.sh check 2412'
```

`check` listens for one beacon for up to 12 seconds, discards the capture and
restores normal Wi-Fi. For a longer passive capture in another Android tool,
use `start 2412`, then run `stop` once you finish. Use `status` to read the
current driver mode.

The QCA6750 monitor interface provides receive operations. Internal packet
injection would require verified transmit support in a compatible vendor
driver and firmware combination for this phone.
