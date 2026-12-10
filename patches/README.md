# Patches

Kernel and bootloader patches used to run mainline Linux on the Galaxy S8
(SM-G950N, `dreamlte`, Exynos 8895).

| dir | what | origin |
|---|---|---|
| `smig0l/kernel/` | 47-patch kernel series, applied in order | [Smig0l/exynos8895_dreamlte](https://github.com/Smig0l/exynos8895_dreamlte) @ `99b9542` |
| `smig0l/uniloader/` | uniLoader: enable the USB PHY supplies (S2MPS17 LDO6/LDO10) | same, for [ivoszbg/uniLoader](https://github.com/ivoszbg/uniLoader) @ `667b769` |
| `smig0l/debug/` | test only: ACPM debugfs PMIC register read/write | same |
| `debug/` | test only, this repo: keep the panel on across kexec, initramfs USB diag | this repo (docs 5c) |

The `smig0l/` files are copied unchanged from the upstream project; they
carry no author headers there. They modify GPL-2.0 code (Linux, uniLoader)
and are redistributed under the same license. Credit and the original
history belong to that project.

## Base

- Written against v7.4-rc5 (`d14d00a5f`).
- **Verified on v7.4-rc6** (`292ac9b69`): all 47 apply unchanged, build, and
  boot Debian 13 from UFS on G950N (docs/02-bringup-log.md 6b).

## Apply

```sh
cd linux                                  # v7.4-rc6
for p in ../patches/smig0l/kernel/*.patch; do git apply "$p"; done
cd ../uniLoader                           # 667b769
git apply ../patches/smig0l/uniloader/0001-dreamlte-enable-usb-phy-ldos.patch
```

The reference build (`out/reference/smig0l/scripts/build-all.sh`) applies
them, builds Image + dtb + initramfs + uniLoader and removes them again.

## Kernel series by area

### USB / PHY

- `0001` phy: exynos5-usbdrd: add Exynos8895 USB DRD PHY support (work in progress)
- `0002` usb: dwc3: exynos: add Exynos8895 glue data (work in progress)
- `0003` arm64: dts: exynos8895: add USB DRD controller and PHY; enable on dreamlte
- `0020` phy: exynos5-usbdrd: exynos8895: support host mode
- `0024` phy: exynos5-usbdrd: exynos8895: Type-C orientation and DisplayPort lanes
- `0026` arm64: dts: exynos8895-dreamlte: USB-C SuperSpeed lanes to the PHY

### USB-C, PMIC, charger, LED

- `0016` mfd: add a Maxim MAX77865 core driver
- `0017` power: supply: add MAX77865 charger and fuel gauge with a charge limit
- `0018` leds: rgb: add the MAX77865 RGB status LED
- `0019` arm64: dts: exynos8895-dreamlte: add the MAX77865 PMIC
- `0021` power: supply: max77865: add the USB OTG VBUS regulator
- `0022` usb: typec: add Samsung S2MM005 Type-C/PD controller driver
- `0023` arm64: dts: exynos8895-dreamlte: USB-C dual role with the S2MM005
- `0025` usb: typec: s2mm005: orientation and DisplayPort alternate mode
- `0043` usb: typec: s2mm005: report DisplayPort HPD to DRM
- `0046` usb: typec: s2mm005: data role from the chip, DR_Swap requests

### UFS storage

- `0007` phy: samsung-ufs: add Exynos8895 UFS PHY
- `0008` scsi: ufs: exynos: add Exynos8895 support
- `0009` arm64: dts: exynos8895: add UFS host and PHY, enable on dreamlte
- `0010` scsi: ufs: exynos: get power mode results from UniPro on Exynos8895
- `0015` scsi: ufs: exynos: Exynos8895: keep core_clk on while gating HCI clocks

### microSD power

- `0004` arm64: dts: exynos8895-dreamlte: power the microSD slot

### WiFi (PCIe + BCM4361)

- `0005` PCI: dwc: add Samsung Exynos8895 host driver, DT node for dreamlte WLAN
- `0006` wifi: brcmfmac: add BCM4361 PCIe support

### Panel / KMS

- `0011` backlight: add S6E3HA6 brightness/on-off over a bootloader-set-up DSIM
- `0012` arm64: dts: exynos8895-dreamlte: add the panel backlight
- `0040` drm: add an Exynos 8895 zero-copy KMS driver for the S-Boot panel
- `0041` arm64: dts: exynos8895-dreamlte: add the zero-copy panel KMS node

### DisplayPort

- `0042` drm: exynos8895: add the DisplayPort output (DECON2 + DP TX)
- `0044` arm64: dts: exynos8895-dreamlte: add the DisplayPort output
- `0045` drm: exynos8895: DP 4 lanes, link retraining, link debugfs
- `0047` drm: exynos8895: PRIME import without swiotlb

### Power off

- `0013` power: reset: add Exynos 8895 power off
- `0014` arm64: dts: exynos8895: use the 8895 power off driver

### CPU DVFS / idle (ACPM)

- `0027` mailbox: exynos: add exynos8895
- `0028` firmware: samsung: acpm: add exynos8895 and its DVFS plugin loader
- `0029` clk: samsung: acpm: add exynos8895
- `0030` arm64: dts: exynos8895: add ACPM and CPU frequency tables
- `0032` arm64: dts: exynos8895: add CPU capacity and energy model
- `0034` arm64: dts: exynos8895: add CPU idle states
- `0035` soc: samsung: add Exynos8895 CPU power-down handshake

### Thermal

- `0031` thermal: samsung: add Exynos8895 TMU driver
- `0033` arm64: dts: exynos8895: add TMU and thermal zones

### GPU (Mali-G71)

- `0036` arm64: dts: exynos8895: add the Mali-G71 GPU
- `0037` arm64: dts: exynos8895: add the GPU OPP table
- `0038` arm64: dts: exynos8895: throttle the GPU

### Touch

- `0039` Input: s6sy761 - reset the controller if it missed the boot event

