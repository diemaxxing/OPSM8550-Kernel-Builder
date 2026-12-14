# USB Wi-Fi adapters for the Nord CE4

## 1. TP-Link TL-WN823N

- USB ID `2357:0109`, USB revision code `0200`, Realtek RTL8192EU, 2.4 GHz.
  Linux probe records list this USB ID for v2 and v3. Use the adapter label
  to determine the retail hardware revision. [USB probe records](https://github.com/linuxhw/LsUSB/blob/master/Server/README.md)
- The crDroid 5.15 tree matches this USB ID in `rtl8xxxu` and uses
  `rtlwifi/rtl8192eu_nic.bin`. The USB Wi-Fi build includes this module.
  [USB matching table](https://github.com/crdroidandroid/android_kernel_oneplus_sm8550/blob/171855a5c76666d6f7afd0a83c6a471ab415dbcc/drivers/net/wireless/realtek/rtl8xxxu/rtl8xxxu_core.c#L6816-L6818) · [Firmware request](https://github.com/crdroidandroid/android_kernel_oneplus_sm8550/blob/171855a5c76666d6f7afd0a83c6a471ab415dbcc/drivers/net/wireless/realtek/rtl8xxxu/rtl8xxxu_8192e.c#L678)
- A separate Linux RTL8192EU driver reports monitor mode and packet injection on
  the TL-WN823N v3. Its compatibility notes mention Linux 5.0. The
  maintained `clnhub` fork documents monitor mode, with no matching crDroid
  injection result for this adapter. The workflow uses the kernel's
  `rtl8xxxu` and its matching firmware. [Older community driver](https://github.com/kimocoder/rtl8192eu) · [Maintained monitor driver](https://github.com/clnhub/rtl8192eu-linux)

## 2. TP-Link TL-WN722N

- USB ID `2357:010c`, USB revision code `0000`, Realtek RTL8188EUS, 2.4 GHz.
  This ID matches the v2/v3 devices. The printed label identifies the retail
  revision. [Kernel driver database](https://cateee.net/lkddb/web-lkddb/R8188EU.html)
- The crDroid 5.15 tree matches the ID in the staging `r8188eu` driver.
  Upstream `rtl8xxxu` gained RTL8188EU support later, so the current
  `rtl8xxxu` bundle does not match this USB ID.
  [crDroid USB table](https://github.com/crdroidandroid/android_kernel_oneplus_sm8550/blob/171855a5c76666d6f7afd0a83c6a471ab415dbcc/drivers/staging/r8188eu/os_dep/usb_intf.c#L43) · [Upstream RTL8188EU support](https://github.com/torvalds/linux/commit/3dfb8e844fa30cceb4b810613e2c35f628eb3e70)
- The experimental **8188eu (TL-WN722N v2/v3)** option builds the legacy
  `aircrack-ng/rtl8188eus` driver at
  `af3bf004458f76b7aec33e9ba552cd382ed1f5c3`. The project documents monitor mode
  and frame injection on Linux and provides Android build notes. This driver
  is deprecated upstream and still needs build and phone verification for
  crDroid 17.0. [Community driver](https://github.com/aircrack-ng/rtl8188eus/tree/af3bf004458f76b7aec33e9ba552cd382ed1f5c3)

## 3. TP-Link Archer TX20U

- USB ID `35bc:0100`, USB revision code `0000`, commonly reported as
  RTL8832BU in the RTL8852BU driver family. This is an AX1800 dual-band
  USB Wi-Fi 6 adapter. [Hardware identification](https://techinfodepot.shoutwiki.com/wiki/TP-LINK_Archer_TX20U)
- The Linux RTL8852BU/RTL8832BU driver lists this exact USB ID. It is a
  separate driver from the `rtl8xxxu` module in the crDroid 5.15 bundle.
  The vendor-based Linux driver supports managed and AP modes and excludes
  monitor mode. The community `rtw89` driver supports the chipset family
  and targets Linux 6.6 and newer. The TX20U remains outside this 5.15 build.
  [Vendor-based driver capabilities](https://github.com/morrownr/rtl8852bu-20250826#supported-features) · [rtw89 kernel requirements](https://github.com/morrownr/rtw89#compatibility)

## 4. Realtek 8812BU AC USB adapter

- USB ID `0bda:b812`, USB revision code `0210`. Windows describes it as a
  Realtek 8812BU USB NIC. Several retail adapters use this ID, so the USB
  descriptor cannot establish its brand or retail model.
- The experimental **rtw88 (RTL8812BU / RTL8822BU)** option builds the
  matching `rtw_8822bu` module and its dependencies from `lwfinger/rtw88`
  revision `f1dd7c3a5b87478ab23c3dbb1f8f0d6b82f3f71c`. It includes
  `rtw88/rtw8822b_fw.bin`. Community reports describe monitor reception
  and injection on Linux, with limitations in some configurations. The
  Nord CE4 build and radio behavior remain unverified.
  [Exact USB ID match](https://github.com/lwfinger/rtw88/blob/f1dd7c3a5b87478ab23c3dbb1f8f0d6b82f3f71c/rtw8822bu.c) · [Community testing](https://github.com/lwfinger/rtw88/issues/355)
