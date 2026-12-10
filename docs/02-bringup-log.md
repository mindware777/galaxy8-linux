# Bring-up log — 2026-12-10

G950N(dreamlte)에 mainline Linux를 올린 첫 부팅까지의 기록.
설계는 `01-design-ai-test-loop.md`, 조사는 `00-research-dreamlte-mainline.md` 참고.

## 요약

| 항목 | 상태 |
|---|---|
| mainline 빌드 (7.4-rc5 + Smig0l 패치) | ✅ 성공 |
| G950N stock `boot.img` 템플릿 repack | ✅ 성공 (37,380,384 B) |
| heimdall BOOT 플래시 | ✅ 성공 |
| 첫 부팅 | ✅ 화면에 Linux 로고/커널 로그 출력 |
| UFS rootfs 마운트 | ❌ 실패 — USERDATA(`sda24`)는 찾음; rootfs 아직 없음/F2FS 미지원 |
| USB gadget (NCM/telnet) | ✅ 동작 — 단 warm reboot 직후엔 `not attached`; replug/PMIC 하드 리셋 후 `configured` (5b절) |
| Debian rootfs 이미지 | ✅ 준비 완료 (8 GiB, 미플래시) |
| WiFi | ⏳ 패치/설정 포함, 펌웨어 블롭 필요 |
| WDT/PMU 자동 복구 루프 | ⏳ 미착수 |

## 1. 환경

- 호스트: Debian, `aarch64-linux-gnu-gcc` 14.2.0, make 4.4.1
- 폰: SM-G950N, OEM LOCK OFF, Download mode `04e8:685d`
- 플래셔: heimdall 2.1.0 (Grimler fork), samloader 2.2.0
- microSD 없음 (SIM/microSD 트레이 파손)

## 2. 빌드

참고 프로젝트 `Smig0l/exynos8895_dreamlte`를 `out/reference/smig0l/`에
클론하고 그 빌드 스크립트를 사용했다.

```sh
cd out/reference/smig0l
sh scripts/fetch-sources.sh   # linux d14d00a5f (7.4-rc5), uniLoader 667b769, busybox 1a64f6a
sh scripts/build-all.sh
```

- `build-all.sh`는 `patches/`를 적용해 빌드한 뒤 종료 시 원복한다.
  주요 패치: USB PHY/DWC3, PCIe + BCM4361 WiFi, UFS, 패널/backlight,
  PMU poweroff, MAX77865 charger/LED, ACPM DVFS/GPU 등.
- 산출물:
  - `linux/out/arch/arm64/boot/Image` 24 MiB
  - `linux/out/arch/arm64/boot/dts/exynos/exynos8895-dreamlte.dtb` 56 KiB
  - `out/ramdisk.cpio.gz` 1.1 MiB (`USB_SERIAL=0`)
  - `out/uniLoader` 26,268,616 B — `blob/Image`, `blob/dtb`, `blob/ramdisk`가
    embed된 fixed-payload chainloader

`out/`는 `.gitignore` 대상이라 저장소에는 커밋되지 않는다.

## 3. G950N boot.img repack

템플릿: `out/stockfw/g950n-boot.img`
(G950N SKC `G950NKSU5DZE1` AP에서 추출, Android bootimg v0, page 2048,
DTBH 5개, `SEANDROIDENFORCE` 포함)

```sh
cd out/reference/smig0l
sh scripts/repack.sh \
  /home/kwang/Documents/git-repos/galaxy8-linux/out/stockfw/g950n-boot.img \
  /home/kwang/Documents/git-repos/galaxy8-linux/out/images/first-boot.img
```

결과 헤더:

| 항목 | 값 |
|---|---|
| HEADER_VER | 0 |
| KERNEL_SZ | 26,268,616 (uniLoader) |
| RAMDISK_SZ | 5,027,651 (stock ramdisk 유지) |
| EXTRA_SZ | 1,144,832 (stock dt.img/DTBH) |
| CMDLINE | empty |
| NAME | `SRPPK29D005KU` |
| 총 크기 | 37,380,384 B |

PIT 기준:

| 파티션 | offset(block) | count(block) | 크기 |
|---|---|---|---|
| BOOT | 14336 | 10240 | 40 MiB |
| RECOVERY | 24576 | 11776 | 46 MiB |

이미지가 BOOT 40 MiB 안에 들어감을 확인하고 플래시했다.

## 4. 플래시와 heimdall 세션 이슈

성공 명령:

```sh
heimdall flash --BOOT out/images/first-boot.img
```

첫 시도는 `Failed to send handshake!`로 실패했다. 원인:

- `heimdall print-pit --no-reboot`로 PIT를 뽑은 뒤, 다음 작업에 `--resume`을
  붙이지 않았다. heimdall 도움말 그대로 `--no-reboot` 후에는 `--resume`이
  필요하다.
- USB 케이블 재연결은 디바이스 번호만 바꾸고 부트로더 세션 상태는
  초기화하지 못했다.
- `--resume`은 `Beginning session...`까지 갔지만 `Failed to begin session!`
  — 재연결로 기존 세션이 무효화된 상태였다.

해결:

1. `Vol Down + Bixby + Power` 약 10초로 강제 재부팅
2. 다시 `Vol Down + Bixby + Power` → Download mode
3. `Vol Up`으로 `Downloading...` 진입
4. **print-pit/detect 없이 바로** `heimdall flash --BOOT` (fresh session)

이후 PIT 다운로드 → BOOT 100% 업로드 → `Rebooting device...`까지 성공.

운영 규칙: **한 번의 부팅에 한 세션**. 진단 목적으로 `print-pit`을 먼저
돌려야 하면 `--no-reboot` 대신 그냥 끝내고, 다음 작업이 필요하면
`--resume`을 붙이거나 폰을 재부팅한다.

## 5. 첫 부팅 결과

플래시 후 폰이 재부팅되어 **Linux 로고와 커널/initramfs 텍스트가 화면에
출력됐다.** 즉 다음은 동작한다:

- uniLoader → mainline kernel 진입
- 디스플레이/패널 콘솔 출력 (Smig0l 패널 KMS + backlight 패치)

initramfs에서 확인된 것 (2026-12-10 화면 사진의 `---- USB report ----` 기준):

- **UFS `USERDATA` 발견, 마운트 실패**: `internal UFS: mount failed`.
  initramfs의 `switch_to()`는 `find_part USERDATA`가 성공한 뒤에만 이
  메시지를 출력한다. 전체 dmesg로 확인: UFS 59.6 GiB `sda`에
  `sda1..sda24`가 잡히고 `USERDATA = sda24`. 마운트 실패는 USERDATA에
  아직 Debian rootfs가 없고 stock이 F2FS인데 커널에 F2FS가 없어서다
  (`exFAT-fs (sda24): invalid boot record signature` 시도 후 실패).
- **USB gadget은 등록되고, 케이블을 꽂으면 정상 열거된다**:
  - `udc: 10c00000.usb state: not attached` (warm reboot 직후)
  - 하지만 케이블을 뽑았다 꽂으면 `state: configured`, 호스트에
    `1d6b:0104`(480 Mbps)와 `enx025338000002`(172.16.42.2)가 나타나고
    `telnet 172.16.42.1` 셸이 열린다.
  - `s2mps17-l6ctrl before/after: 00000074 000000f4`
  - `s2mps17-l10ctrl before/after: 0000004c 000000e4`
  - `phy driver: exynos5_usb3drd_phy`, `dwc3 glue: dwc3`
  - PHY: `USBCON version 0x00010000, registers shifted`,
    `init done: CLKRST=001b0048 UTMI=00000660 LINKSYSTEM=000001c0 TEST=00000000`
  - `device mode: UTMI=00000660 PARAM0=271de71a` — role switch 기본값이
    peripheral로 잡혀 PHY가 device mode로 초기화됐다.
  - `usb: gadget bound to 10c00000.usb, net if usb0, serial off`
  - LINKSYSTEM `0x1c0` = FLADJ 0x20 + `FORCE_BVALID` + `FORCE_VBUSVALID`.
  - **케이블은 부팅 내내 연결돼 있었다.** 그런데도 warm reboot 직후에는
    호스트가 열거하지 못한다. 원인과 재현/복구 방법은 5b절에 정리했다.
- **WiFi `brcmf_fw_crashed: Firmware has halted or crashed`는 오탐**:
  initramfs에 `/lib/firmware`가 없어 `brcmfmac4361-pcie.bin` 요청이 실패한다.
  `brcmf_alloc()`이 probe 중에 `bus_if->drvr`를 연결하므로,
  `brcmf_pcie_setup()`의 fail 경로가 `brcmf_fw_crashed()`를 호출해 이
  메시지를 출력한다. Debian rootfs에 펌웨어를 넣으면 사라진다.
- `cfg80211: failed to load regulatory.db` (error -2)도 같은 이유다.
- `gpio-keys` WARN은 7.4-rc5 코어의 `gpiolib.c:435 gpiochip_get_direction`
  (`gpio_shared_proxy_get_direction` → `gpiochip_add_data`) 경고다.
  `input1`은 정상 등록되어 버튼은 동작하고, 기능상 무해하다.
- `brcmf_pcie_remove`의 `__flush_work` WARN도 펌웨어 없는 probe 실패
  경로에서 나온 것으로, 같은 오탐 계열이다.
- microSD가 없으므로 initramfs는 화면 로그 + (USB가 살아나면)
  `telnet 172.16.42.1` 상태로 머문다.

## 5b. USB enumeration: warm reboot vs hard reset (2026-12-10)

케이블을 **꽂은 채** warm reboot하면(`heimdall`의 `Rebooting device...`, 커널
`reboot -f`) 호스트가 gadget을 열거하지 못한다. **케이블 replug** 또는
**PMIC 하드 리셋(전원 버튼 10초)** 후에는 정상 동작한다. 소프트웨어 재초기화로는
복구되지 않는다.

### 실패 상태 실측

dwc3 `regdump`와 PHY `devmem`으로 확인한 warm reboot 직후 값:

```text
DCTL            = 0x80000000   RUN_STOP=1 (D+ pull-up 요청됨)
GCTL            = 0x30c12004   PRTCAP=2 (device)
DCFG            = 0x000c0000
DSTS            = 0x008e0001   FS, link state 3, SOFFN=0, DEVCTRLHLT=0
DEVTEN          = 0x00000257
GEVNTCOUNT(0)   = 0x00000000
GUSB2PHYCFG(0)  = 0x40102500
LINKSYSTEM      = 0x000001c0
PHYUTMI         = 0x00000660
PHYCLKRST       = 0x001b0048
PHYPARAM0       = 0x271de71a
PHYTEST         = 0x00000000
```

```text
role 10c00000.usb-role-switch = device
typec port0: data=device, power=sink, orientation=reverse (CC2)
s2mm005: attached 1, power sink, data device, func_state pe 29
max77865-charger: online=1, Charging
```

호스트 커널 로그:

```text
usb 1-2: USB disconnect, device number N     ← warm reboot 순간
(그 뒤 새 connect / descriptor 에러 없음)
```

즉 **UDC·role·typec·s2mm005·충전기(VBUS)는 모두 정상**이고, 컨트롤러도
device mode에서 RUN_STOP=1이다. 그런데도 호스트에는 D+ pull-up이 전기적으로
나타나지 않는다.

### 정상 상태(리플러그/하드 리셋 후)와 비교

DCTL·UTMI(`0x660`)·role·typec은 실패 상태와 동일하다. PHY에서 달라지는 것은
SS/클럭/링크 상태 비트뿐이다:

```text
LINKSYSTEM  bit27 (XHCI_VERSION_CONTROL)   0x08000000
PHYCLKRST   bit31 (EN_UTMISUSPEND)         0x80000000
PHYPARAM1   bit31 (PHY_RESET_SEL)          0x80000000
PHYTEST     bit3  (POWERDOWN_SSP)          0x08
LINKPORT    bit3                           0x08
```

정상 열거 시: `1d6b:0104` @ 480 Mbps, `enx025338000002` = 172.16.42.2,
`telnet 172.16.42.1` 셸 동작. `UDC state = configured`, `current_speed =
high-speed`.

### 시도했지만 효과 없음

- `soft_connect` disconnect/connect (DCTL `RUN_STOP` 토글)
- PHY VBUS/pull-up 비트 devmem pulse
  (`PHYUTMI` `VBUSVLDEXT|VBUSVLDEXTSEL`, `LINKSYSTEM` `FORCE_VBUSVALID`)
- `dwc3` unbind/rebind (드라이버 재프로브 → `phy_exit/init` + `phy_power_on`):
  warm reboot 상태에서는 여전히 호스트에 안 잡힘
- 호스트 `usbreset`: 루트허브는 거부. 루트허브 `wHubCharacteristic = 0x000a`
  = **per-port power switching 없음** → USB 클래스 요청으로 VBUS cycle 불가

### 효과 있음

- **케이블 replug** (VBUS off→on)
- **PMIC 하드 리셋**: 전원 버튼 ~10초. 이때는 초기 gadget bind부터 열거되고
  (호스트 Device 19), 진단용 dwc3 재프로브가 한 번 더 재열거한다(Device 20).

### 해석

USB 스택은 정상이다. warm reboot에서는 USB PHY 아날로그가 VBUS edge/PMU
리셋 없이 이전 세션 상태를 유지해, `RUN_STOP=1`이어도 D+ pull-up이 실제
핀에 나타나지 않는 것으로 보인다. 커널/드라이버 수준의 재초기화로는 해소되지
않고, **VBUS를 실제로 끊거나 PMIC/PMU를 리셋**해야 한다.

### AI 루프 영향과 대책

플래시 후 warm reboot만으로는 USB가 죽으므로, 부팅 후 호스트가 제어 가능한
하드 리셋 경로가 필요하다:

1. **per-port power switching을 지원하는 USB 허브 + `uhubctl`** —
   포트 VBUS를 소프트웨어로 cycle (가장 깔끔)
2. **USB VBUS 릴레이/스위치** — 케이블 전원을 호스트 GPIO/릴레이로 차단
3. **전원 버튼 릴레이** — PMIC 하드 리셋을 흉내
4. ~~uniLoader/PMU에서 매 부팅 시 USB PHY를 power-cycle(LDO6/LDO10 또는
   PHY reset)하는 방법~~ — **효과 없음** (5c절)

### 진단 이미지/수집물

- `out/images/diag-usb.img` — initramfs에 dwc3 `regdump`(DCTL/DSTS/GCTL/
  GEVNTCOUNT), role/typec/s2mm005/charger 상태, `soft_connect` cycle 추가
- `out/images/diag-usb2.img` — 위에 dwc3 재프로브(phy power-cycle) 추가
- initramfs 수정은 `out/reference/smig0l/initramfs/init`에만 있고
  (`out/`는 gitignore), 커널 패치는 건드리지 않았다.
- 전체 로그: `/tmp/opencode/phone-dmesg.txt`, `phone-working.txt`,
  호스트 dmesg(`/tmp/opencode/host-dmesg-stuck.txt`)

## 5c. warm reboot USB: 소프트웨어 복구 시도 (2026-12-10)

5b의 "VBUS/PMIC 리셋 없이는 안 된다"를 소프트웨어로 우회하려는 실험.
결론: **아래 방법 모두 warm reboot 후 USB를 살리지 못했다.**

### PHY LDO power-cycle — 효과 없음

- 디버그 패치 `0042-DEBUG-acpm-debugfs-pmic-rw`(`patches/smig0l/debug/`)로
  APM 경유 S2MPS17 레지스터 쓰기 (`/sys/kernel/debug/exynos-acpm/pmic`).
- LDO6(`0x42`, USB HS)·LDO10(`0x47`, USB SS)은 리눅스에 드라이버가 없고
  **uniLoader**가 켠다(`patches/uniloader/0001`, before/after는 `/chosen`).
- dwc3 unbind → enable 비트[7:6] clear → 1/3/10 s → 복원 → bind.
  쓰기는 실제로 반영됨(`l6 f0→30→f0`, `l10 e4→24→e4`), 결과는 모두
  `not attached`.
- dwc3 재바인드 시 configfs가 gadget을 스스로 다시 붙이므로 `UDC` 쓰기의
  `EBUSY`는 무해하다(`DCTL=0x80000000`).

### MAX77865 MUIC 스위치 — 원인 아님

- MUIC는 I2C `0x25`(PMIC `0x66`과 같은 버스, `i2c-2`)에서 응답, ID `0x65`.
- warm reboot 상태: `04=02 05=41(VBUS, SDP) 0c=ff 0d=81(LowPwr)`.
- CTRL1(`0x0c`) open(`c0`) → USB(`c9`) 토글: 효과 없음.
- 정상 상태(replug 후)에서도 `0c=c9 0d=81`로 같고, **정상 상태에서 `0c=c0`
  (open)을 써도 USB가 끊기지 않는다** → 이 레지스터는 USB-C D+/D- 경로에
  없다.

### 호스트 — 정상

- 케이블을 뽑으면 포트 `1-2`가 즉시 사라진다. 호스트가 장치를 계속 들고
  있던 경우는 폰이 D+ pull-up을 유지한 채 멈춘 상태였다.
- 호스트 Type-C 포트 없음(`/sys/class/typec` 비어 있음) — 폰은 USB 2.0
  버스(Bus 001)에 연결. C-to-C + PD Hard Reset/CC 분리로 VBUS를 끊는
  방법은 이 환경에선 불가.

### CPU hotplug

- `cpu7/online=0`(PSCI CPU_OFF) 성공, `online=1` 실패
  (`CPU7: failed to come online`). 실패한 CPU는 "stuck"으로 남아 이후
  일반 kexec가 `EBUSY`(`Can't kexec: CPUs are stuck in the kernel`).

### kexec ("상주 리눅스 + kexec" 구상) — 미완

S-Boot를 거치지 않는 재부팅이면 USB가 유지되는지 보려는 실험. 도구는
`tools/kexec/` (static nolibc `kx`, `swreset.S`, `wrap-uniloader.py`).
`CONFIG_KEXEC_FILE=y`, `CONFIG_KEXEC`(kexec_load)는 없음.

| payload | 결과 |
|---|---|
| 같은 커널 Image (+`nosmp`, `initcall_debug`) | `Bye!` 후 무반응 (화면/USB/LED) |
| uniLoader + arm64 Image 헤더 | `Bye!` 후 무반응, uniLoader fb 로그도 없음 |
| 88 B `swreset.S` (PMU SWRESET) | **동작** — 폰 재부팅 (삼성 로고 없이) |

- `Bye!` = arm64 `machine_kexec()`의 마지막 출력 → 이전 커널의 handoff와
  CPU의 payload 진입은 정상. 큰 payload(커널/uniLoader)가 진입 직후 죽는다.
- `KEXEC_FILE_DEBUG`: kernel `0xf1300000`(memsz 0x1870000), initrd
  `0xf2b70000`, dtb `0xf2d00000` — `/proc/iomem`상 `ec000000-ffffffff
  reserved` 안. 일반 부팅은 uniLoader `0x8008_0000`, 커널 `0x9000_0000`.
- LED 마커 initramfs(빨강=init 진입): LED 꺼짐 → init 이전에 죽음으로
  판단. 단 **이 LED가 물리적으로 켜지는지 아직 확인 못 함**.
- 화면: 원래 백라이트 `.shutdown`이 패널을 끄므로 kexec 후 검게 보인다.
  `patches/debug/0050-DEBUG-keep-panel-on-across-kexec.patch`로 패널을
  유지하면 `Bye!` 화면이 그대로 남는다. KMS `.shutdown`까지 건너뛰면
  DECON G0가 이전 커널의 CMA 버퍼를 계속 스캔해 새 커널 출력이 안 보인다.
- 폰이 "꺼졌다"고 본 첫 시도들은 실제로는 화면만 꺼진 멈춤이었다.

남은 가설과 다음 실험(재개 시):

1. 배치/크기: `swreset`를 25 MB로 패딩해 커널과 같은 위치에서 실행되는지
2. RAM/스택 쓰기, 캐시·MMU 켜기를 payload에 단계별 추가 (이분 탐색)
3. `CONFIG_KEXEC=y`로 uniLoader를 `0x80080000`에 고정 로드 (`tools/kexec/kxl.c`)
4. 그래도 안 되면 삼성 EL2(uH/RKP) 등 하위 펌웨어 제약 의심

### 진단 이미지/수집물 (5c)

- `out/images/diag-usb-ldo.img` — LDO power-cycle (+0042)
- `out/images/diag-usb-muic.img` — MUIC 덤프/토글 + LDO (+0042)
- `out/images/diag-kexec.img` / `diag-kexec2.img` — 0042 + 0050 (kexec 화면)
- initramfs 진단 diff: `patches/debug/initramfs-usb-diag.patch`
  (Smig0l `initramfs/init` 기준)

## 6. Debian rootfs 준비 (미플래시)

debootstrap 대신 Debian 공식 cloud rootfs tar를 사용했다.

```text
https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-arm64.tar.xz
```

- tar 내부 `disk.raw`의 파티션 1(root ext4)만 추출 →
  `out/rootfs/rootfs.ext4`
- `e2fsck -f` + `resize2fs`로 **8 GiB** 확장
- 파일시스템 라벨 `debian-root`
- 내용: Debian 13.8 (trixie), 사용량 ~800 MiB

아직 할 일:

- fstab: `PARTUUID=... /` → `LABEL=debian-root /`, `/boot/efi` 항목 제거
- cloud-init 비활성화 (`/etc/cloud/cloud-init.disabled`)
- WiFi 펌웨어 설치
- USERDATA 플래시 (기존 Android 데이터 삭제 — 사용자 확인 필요)

## 6b. Debian on UFS USERDATA + v7.4-rc6 (2026-12-10)

**Download mode 없이** USB 케이블 replug만으로 진행했다.

### rootfs 설치 (initramfs telnet 셸에서)

1. 호스트: `rootfs.ext4` 복사본을 `e2fsck -f` → `resize2fs -M` → 1.5 GiB로
   다시 늘림 → pigz (266 MB). `out/rootfs/userdata-work.ext4{,.gz}`
2. 폰: `wget -O - http://172.16.42.2:8000/userdata.ext4.gz | gunzip |
   dd of=/dev/sda24 bs=1M conv=fsync` — 1.5 GB를 20 s(76.7 MB/s).
   읽기 SHA-256이 원본과 일치.
3. 폰: `tools/debian/setup-userdata.sh /tmp/authorized_keys`
   - fstab `LABEL=debian-root / ext4 ...,x-systemd.growfs` (첫 부팅 시
     54 GB로 자동 확장), `/etc/s8-ufs-root` 마커
   - cloud-init 비활성, unattended-upgrades 제거, hostname `dreamlte`
   - `50-usb0.network`(172.16.42.1/24 + DHCP 서버)
   - ssh: 호스트 키 생성 drop-in(`ssh-keygen -A`), 호스트 공개키 등록
   - 콘솔 root 비밀번호는 `ROOTPW=`로 줄 때만 설정 (저장소에 두지 않음)
4. `reboot -f` → replug → `ssh root@172.16.42.1`. Android 데이터는 삭제됨.

결과: Debian 13 (trixie), `/dev/sda24` ext4 54 GB, `systemctl
is-system-running` = `running`, failed unit 없음.

### 커널: v7.4-rc6, Debian에서 BOOT에 직접 쓰기

- Smig0l 참조 트리(`out/reference/smig0l/linux`, shallow)에 `v7.4-rc6`
  (292ac9b69) fetch → checkout. 패치 0001–0047이 그대로 적용됨.
- `build-all.sh`(디버그 패치 없음) → `repack.sh` → `out/images/boot-rc6.img`
- `tools/flash-boot-ssh.sh out/images/boot-rc6.img --reboot`:
  ssh로 전송 → `/dev/sda7`(BOOT, 40 MiB, Linux에서 rw)에 dd → readback
  SHA-256 확인 → reboot. 재부팅 후 replug.
- 이전 BOOT 백업: `out/images/boot-backup.bin` (= diag-kexec2.img)
- 결과: `7.4.0-rc6`, CPU 8개, Debian `running`.

**커널 교체 루프 = 빌드 → `flash-boot-ssh.sh` → replug.** 새 커널이
부팅에 실패하면 download mode + heimdall로 이전 이미지를 다시 쓴다.

### WiFi (BCM4361 b0)

- 순정 `system.img`(sparse → 직접 만든 python simg2img) → debugfs로
  `/vendor/etc/wifi` 추출 → `out/stockfw/wifi/wifi/` (비공개 blob, 커밋 금지)
- brcmfmac: `BCM4361/3` = b0. Android 데이터가 지워져 `.cid.info`를 모르므로
  Smig0l 폰과 같은 `nvram.txt_r02j_b0` + `bcmdhd_sta.bin_b0` 사용
  (`install-wifi-firmware.sh`, `NVRAM=`)
- `/usr/lib/firmware/brcm/`, `brcmfmac-bind.service`(부팅 시 재바인드)
- cloud 이미지에 없던 패키지를 호스트에서 받아 `dpkg -i`
  (`out/debs/`): wpasupplicant, iw, wireless-regdb, libnl-3/genl/route,
  libpcsclite1
- 펌웨어 `13.38.64 (B0 Network/rsdb)` 로드, `wlp1s0` 스캔 동작.
  AER `CmpltAbrt` 경고 1회(복구 콜백 없음 메시지, 동작에는 영향 없음)
- 접속: `wpa_passphrase`로 `/etc/wpa_supplicant/wpa_supplicant-wlp1s0.conf`
  (PSK 해시만, 0600) + `wpa_supplicant@wlp1s0` enable + `60-wlan.network`
  (DHCP) → 2.4 GHz AP 연결, DHCP 주소/기본 경로, 인터넷 동작.
  `networkctl reload`가 필요했다(설정 추가 후 `unmanaged`).
- `systemd-timesyncd` 동기화 OK, `apt-get update` OK.
- cloud 이미지의 `linux-image-*-cloud-arm64`, grub/shim 패키지는 이 기기에서
  쓰이지 않는다(제거 후보).

## 7. WiFi 상태

- 순정 mainline에는 Exynos8895 PCIe host와 BCM4361 지원이 없다.
- 참고 패치 `0005`(PCIe host) + `0006`(brcmfmac BCM4361)가 빌드에 포함됐고
  config도 `BRCMFMAC_PCIE`를 켠다.
- G950N vendor DTB에서 동일 하드웨어 확인:
  - PCIe0 `0x116A0000`
  - `WLAN_EN` gpj1-3, `HOST_WAKE` gpa0-7
  - `samsung,brcm-wlan` 노드
- 필요한 펌웨어 (G950N stock `system.img`의 `/vendor/etc/wifi/`):
  - `bcmdhd_sta.bin_*` → `/lib/firmware/brcm/brcmfmac4361-pcie.bin`
  - `nvram.txt_*` → `brcmfmac4361-pcie.txt`
  - `bcmdhd_clm.blob` → `brcmfmac4361-pcie.clm_blob`
- NVRAM 변형은 Android `/data/vendor/conn/.cid.info`로 결정하는 것이 정확하다.
- initramfs에는 펌웨어가 없어서 위 `brcmf_fw_crashed` 오탐이 뜬다
  (5절 참고). rootfs에 펌웨어를 설치하면 해결된다.
- 블루투스는 미착수.

## 8. 다음 단계

1. ~~USB 확인~~ 완료 — replug/PMIC 하드 리셋 후 `configured`,
   `telnet 172.16.42.1` 셸로 전체 dmesg 수집 (5b절)
2. **USB 자동 복구: 하드웨어로 결정** — 소프트웨어 시도(LDO, MUIC, kexec)는
   모두 실패(5c절). PPPS 지원 허브 + `uhubctl` 우선, 대안은 VBUS/전원 릴레이.
   kexec는 나중에 AI 루프 가속용으로 재개(5c절 "남은 가설")
3. ~~Debian rootfs 플래시~~ 완료 (6b절)
4. ~~fstab/cloud-init/WiFi 펌웨어, switch_root, ssh~~ 완료 (6b절) —
   WiFi 접속, 시간 동기화, apt도 완료
5. M1/M2: PMU INFORM·scratch, WDT 스파이크
6. BOOT=known-good / RECOVERY=test 슬롯 + 자동 복구 루프

## 9. 산출물 위치 (커밋 제외)

```text
out/stockfw/G950N-SKC-G950NKSU5DZE1.zip       stock firmware
out/stockfw/g950n-boot.img                    G950N repack 템플릿
out/images/first-boot.img                     첫 부팅 이미지 (37,380,384 B)
out/images/diag-usb.img                       USB 진단 1 (regdump/role/typec)
out/images/diag-usb2.img                      USB 진단 2 (+ dwc3 재프로브)
out/images/diag-usb-ldo.img                   USB 진단 3 (PHY LDO cycle)
out/images/diag-usb-muic.img                  USB 진단 4 (MUIC + LDO)
out/images/diag-kexec2.img                    kexec 화면 유지 (현재 BOOT에 플래시됨)
out/rootfs/rootfs.ext4                        Debian 13.8, 8 GiB, label debian-root
out/reference/smig0l/                         참고 프로젝트 + 빌드 산출물
```
