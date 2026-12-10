# Galaxy S8 (SM-G950N) mainline Linux

## Goal
Latest kernel + debian install on galaxy S8

## Step
Make AI driven test environment (PC -> usb -> phone)
can reboot, flash.

## Current status (2026-12-10)

- [x] mainline 7.4-rc5 + Smig0l patches build
- [x] G950N stock `boot.img` repack (37.4 MB, fits the 40 MiB BOOT partition)
- [x] heimdall BOOT flash and first boot — Linux logo/console on the panel
- [x] USB gadget (NCM/telnet) — works after a cable replug or PMIC hard
  reset: `1d6b:0104` @ 480 Mbps, `enx025338000002` = 172.16.42.2,
  `telnet 172.16.42.1` shell
- [ ] USB enumeration after warm reboot — UDC/role/typec/charger all correct
  (`RUN_STOP=1`, device mode) but the host sees no D+ pull-up until a
  replug/hard reset (docs 5b). Software fixes tried and failed: PHY LDO
  power-cycle, MAX77865 MUIC switch, kexec reboot (docs 5c) → plan: PPPS
  hub + `uhubctl`
- [ ] kexec "resident Linux" loop — handoff works (88 B SWRESET payload
  runs), kernel/uniLoader payloads die right after `Bye!` (docs 5c,
  `tools/kexec/`)
- [x] Debian 13 on UFS `USERDATA` (`sda24`, ext4 54 GB) — written from the
  initramfs over USB, `ssh root@172.16.42.1` (docs 6b)
- [x] Kernel v7.4-rc6 + Smig0l patches, BOOT written from Debian with
  `tools/flash-boot-ssh.sh` (no Download mode; replug after reboot)
- [x] WiFi firmware (BCM4361 b0, stock blobs) + wpa_supplicant/iw, scan works
- [x] WiFi connection (wpa_supplicant + networkd DHCP), NTP, apt over WiFi
- [ ] WDT/PMU auto-recovery loop — also needed to recover USB after a flashed
  (warm) boot

Full log: `docs/02-bringup-log.md`. Patches: `patches/README.md`.

## Bootloader goal

AI-driven loop: PC builds → flashes → reboots → collects logs → decides,
with no human intervention. Stock S-Boot is locked and always boots the BOOT
partition; if a test kernel hangs, there is no remote way back to Download
mode. Recovery therefore has to live in a small bootloader layer that test
builds cannot break.

Target (fork/extend uniLoader):

1. Stable layer: BOOT holds the known-good Linux (conductor) and is never
   rewritten by test builds.
2. Test slot: each test image (shim + kernel + dtb + initramfs) is flashed to
   RECOVERY and booted one-shot via `reboot recovery` (PMU INFORM3 reason 4).
   S-Boot loads the image, so the shim needs no storage driver. microSD is
   unavailable on this unit (SIM/microSD tray broken); a UFS-read shim is a
   later option, not needed for the loop.
3. Watchdog: the shim arms the Exynos WDT (base 0x10060000) before jumping.
   If the test never reaches its success handshake, the WDT resets the SoC;
   S-Boot then normal-boots BOOT, or the shim (seeing a dirty attempt in PMU
   scratch) requests Download mode.
4. Success handshake: the test OS marks the attempt clean through PMU scratch
   registers, so a deliberate reboot does not look like a crash.
5. Host side: heimdall for BOOT/RECOVERY flashes, USB NCM/ssh and
   pstore/ramoops for logs, `heimdall --wait` to catch Download mode.

Status of upstream uniLoader: minimal fixed-payload chainloader. Kernel, dtb
and ramdisk are embedded at build time; it has no storage driver, no menu, no
attempt counter, no fallback, and no Exynos watchdog. Smig0l's uniLoader patch
only enables USB PHY LDOs. The boot menu/fallback is new work, not
configuration.

Non-goals: replacing S-Boot (not possible), full U-Boot port (unless the
minimal loader proves insufficient).

Fallback if a hung kernel still cannot be recovered in software: hardware
key/power automation (servo/relay), added only if needed. The same hardware
is the most reliable fix for the warm-reboot USB enumeration issue
(`docs/02-bringup-log.md` 5b): a PPPS hub + `uhubctl`, a VBUS switch, or a
power-key relay for a PMIC hard reset.

## Download mode / bootstrap

- S-Boot is separate from the BOOT partition. Even if our bootloader is
  completely broken, Download mode is still reachable with
  Vol Down + Bixby + Power (USB connected), and can be reflashed with
  `heimdall flash --BOOT ...`. Never flash BOOTLOADER/BOTA*/CM/ECT/PIT/EFS.
- Once the bootloader runs, it can request Download mode by itself:
  PMU `INFORM2 = 0x12345678`, `INFORM3 = 0x12345670 | reason`
  (`reason 0x1` = download, `0x4` = recovery), then `SWRESET` at PMU `0x400`.
  S-Boot reads these after a software reset (proven by WawaOS patch 0002).
- Fallback chain: bootloader fails N times → request download → S-Boot enters
  Download mode → PC `heimdall --wait` flashes a known-good image. Keys remain
  the last-resort recovery.
- PMU DumpGPR must be cleared before SWRESET or the reset can hang
  (WawaOS `exynos_dfd_reset_enable`); replicate those writes in the bootloader.

## Docs

- `docs/00-research-dreamlte-mainline.md` — upstream/reference survey, PIT,
  stock `boot.img`/vendor DTB analysis
- `docs/01-design-ai-test-loop.md` — approved BOOT=known-good /
  RECOVERY=test-slot design
- `docs/02-bringup-log.md` — 2026-12-10 build, flash and first-boot log

## Spec
SM-G950N / Exynos 8895

