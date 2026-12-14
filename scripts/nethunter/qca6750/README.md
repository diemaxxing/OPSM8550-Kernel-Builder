# Nord CE4 internal Wi-Fi

`verify_monitor.py` checks passive receive on the phone using the installed
`benz-monitor.sh` helper and a root USB ADB shell. It decodes five 802.11
beacons and checks their radiotap channel field against the requested frequency.
The capture stays in memory and the helper restores normal Wi-Fi afterward.

```sh
python scripts/nethunter/qca6750/verify_monitor.py --frequency 2412
```

On the tested Nord CE4 running crDroid 17.0 with kernel
`5.15.227-g171855a5c766`, the verifier decoded five beacons at 2412 MHz
(channel 1) and five at 2437 MHz (channel 6). The radiotap frequency matched in
both runs, and the driver returned to mode 0 after each capture.

The Nord CE4 loads `qca_cld3_qca6750.ko` from the ROM. The corresponding
QCACLD-3.0 monitor interface has open, stop and statistics callbacks. It lacks
a transmit callback. This driver is supplied separately from the kernel image
produced by the AnyKernel3 workflow. I found no verified internal injection
port for the Nord CE4 on this crDroid build.

- [Nord CE4 module loading list](https://github.com/crdroidandroid/android_device_oneplus_benz/blob/17.0/modules.load#L101)
- [Pinned crDroid monitor interface implementation](https://github.com/crdroidandroid/android_kernel_oneplus_sm8550-modules/blob/619aa2aab4788b7f2d1fbf66f02ac5d3b6f31e55/qcom/opensource/wlan/qcacld-3.0/core/hdd/src/wlan_hdd_main.c#L6155-L6161)
- [Kali QCACLD support](https://www.kali.org/docs/nethunter/wireless-cards/#qualcomm-internal-wifi-chipsets-wlan0)
