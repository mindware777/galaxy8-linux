# dreamlte mainline kernel 부팅 사례 조사

- 작성일: 2026-12-10
- 대상 기기: Samsung Galaxy S8 **SM-G950N** (codename `dreamlte`, Exynos 8895)
- 질문: "누군가 최신 mainline kernel을 dreamlte에 올린 적이 있는가?"
- 조사 범위: upstream Linux, uniLoader, postmarketOS/Nura, GitHub 공개 프로젝트

> 증거 수준: 아래 내용은 공개 저장소의 README/커밋 기록/릴리스 기준입니다.
> 우리가 직접 빌드·플래시·부팅하여 재현한 것은 아직 아닙니다.

## TL;DR

1. **있다.** 2026년 12월 현재 SM-G950F(dreamlte)에서 mainline 7.3/7.4-rc5 + Debian을
   부팅한 공개 프로젝트가 최소 2개 확인된다.
2. **SM-G950N 공개 사례는 아직 확인되지 않았다.** 같은 SoC/dreamlte DTS를 쓰므로
   가능성은 높지만, `boot.img` 템플릿과 부트로더 차이를 검증해야 한다.
3. **upstream 단독으로는 minimal initramfs shell 수준이다.** 실사용 부팅
   (UFS/디스플레이/Wi-Fi)에는 커뮤니티 패치가 필요하다.
4. 우리 프로젝트의 차별점은 "최신 커널 부팅" 자체가 아니라
   **G950N 검증 + AI-driven PC→USB→phone 플래시/테스트 루프**에 있다.

## 1. 타임라인

| 날짜 | 사건 |
|---|---|
| 2024-09-20 | Ivaylo Ivanov, `[PATCH v5] Add minimal Exynos8895 SoC and SM-G950F support` |
| 2024-10-02 | initial dreamlte DT merge (`296621bfa3dde`) → v6.13 |
| 2025-02-05 | microSD + touchscreen 추가 (`2e7281e6`, `0cbf9ca`) → v6.15 |
| 2026-03 / 2026-08 | DTS cleanup 성격 커밋 (`90f771a`, `bf1aee1`) |
| 2026-12-05 | `fozdemir22/wawaos-kernel` beta1 공개 (mainline 7.3) |
| 2026-12-06 | `Smig0l/exynos8895_dreamlte` 첫 커밋 (mainline 7.4-rc5 + Debian) |
| 2026-12-09 | WawaOS beta 2.1 릴리스 |
| 2026-12-10 | 본 조사 작성 |

kernel.org 기준(2026-12-06): mainline `7.4-rc6`, stable `7.3.8`,
LTS `6.18.67` / `6.12.121`, linux-next `next-20261209`.

## 2. 참고 프로젝트 A — `Smig0l/exynos8895_dreamlte`

- URL: <https://github.com/Smig0l/exynos8895_dreamlte>
- 공개: 2026-12-06, 최근 커밋 2026-12-09

### 스택

- mainline **7.4-rc5** (`torvalds/linux` @ `d14d00a5fea1`), patch 0001–0041 (중간 결번 포함)
- **Debian trixie arm64**
- uniLoader (`ivoszbg/uniLoader` @ `667b7696e7fb`)를 stock `boot.img`의 kernel 슬롯에 넣어
  S-Boot에서 부팅
- busybox 1.36.1 static initramfs

### README/커밋 기준 동작 상태 (2026-12-07)

- Boot via uniLoader: works
- CPUs/RAM: 8 cores, 4 GB
- CPU freq scaling: cpufreq-dt + schedutil via ACPM (patches 0027–0030)
- CPU idle: PSCI core power down, 짧은 테스트 통과 (장기 테스트 필요)
- Thermal: TMU 13 probes, thermal zones
- Display: zero-copy KMS driver `exynos8895` (DECON0/DSIM, page flip)
- Brightness/display on-off: `/sys/class/backlight/panel`
- Touchscreen: s6sy761 (warm reboot reset patch)
- Buttons, power off/reboot
- USB gadget: CDC NCM (always on) + optional CDC ACM
- microSD: high speed (~41 MHz), UHS 없음
- **Debian on internal UFS: boots** (USERDATA `sda24`, default root)
- Debian on SD: fallback
- Wi-Fi: BCM4361 PCIe, WPA2/DHCP/DNS/NTP/apt
- Internal UFS: HS-G3 x2, all LUNs visible, USERDATA 외 read-only udev
- GPU: Panfrost 20 cores, devfreq 260–546 MHz, Mesa 26.1.6 (trixie-backports),
  glmark2 308→541 FPS @ 1440×2960 off-screen
- Desktop: sway on panel, 60 FPS vsync, wvkbd
- Battery/charger/LED: MAX77865
- 미구현: Bluetooth, audio, modem, camera, PMIC driver, RTC, suspend/runtime PM,
  sensors

### 플래시/부팅 기록

- TWRP + adb로 USERDATA에 이미지 write: **성공** (256 MiB chunks, sha256 checked)
- Download mode: BOOT flash는 성공, USERDATA는 WSL2/usbipd 경유 시 실패 기록
  (native Linux에서는 미검증)
- 부팅 체인: S-Boot → `boot.img` → uniLoader → Image + dtb + initramfs → Debian

### 주의

- **SM-G950F 기준**. G950N 아님.
- 저장소 라이선스 메타데이터 없음. kernel patch는 GPL-2.0 derivative로 볼 수 있으나,
  스크립트/문서 재사용 시 라이선스 확인 필요.
- 2026-12-06 공개된 매우 최근 프로젝트. 우리가 직접 재현한 것은 아님.

## 3. 참고 프로젝트 B — `fozdemir22/wawaos-kernel`

- URL: <https://github.com/fozdemir22/wawaos-kernel>
- 공개: 2026-12-05, beta 2.1: 2026-12-09
- XDA: <https://xdaforums.com/t/rom-beta-g950f-wawaos-independent-os-on-mainline-linux-7-3.4811661/>

### 스택

- mainline **7.3** + 14개 패치
- WawaOS: TWRP-flashable zip (beta 2.1, 2026-12-09, 27 MB)
- GPL-2.0

### 패치 목록

| patch | 내용 |
|---|---|
| 0001 | UFS (host + PHY) |
| 0002 | restart via PMU, restart to recovery/download |
| 0003 | touchscreen s6sy761 software reset |
| 0004 | PCIe + BCM4361 Wi-Fi |
| 0005 | ACPM S2MPS17 PMIC (read-only) |
| 0006 | ABOX audio playback |
| 0007 | Mali-G71 power/clock for Panfrost |
| 0008 | display dma-buf + double buffering |
| 0009 | front/rear camera (1080p60) |
| 0010 | MFC v11 H.264 encoder |
| 0011 | USB device mode (DWC3 + PHY) |
| 0012 | MFC v11 H.264 decoder |
| 0013 | MFC decoder clean close |
| 0014 | MFC keep-alive |

### 부팅 방식

- S-Boot → uniLoader (unmodified, `dreamlte_defconfig`,
  `CONFIG_SIMPLE_FB` off, `CONFIG_LOGLEVEL=0`) → Linux
- `boot.img` kernel 슬롯에 uniLoader를 넣고 Samsung header/ramdisk/DT/trailer 유지
- WawaOS installer가 폰에서 이 작업 수행

### 주의

- **SM-G950F / G950FD only** (README/release 명시)
- proprietary firmware는 포함하지 않고, 설치 시 폰의 stock firmware에서 복사
- 2026-12-05 공개, 우리가 직접 재현한 것은 아님

## 4. upstream Linux 상태

- `arch/arm64/boot/dts/exynos/exynos8895-dreamlte.dts`는 7.4-rc6 기준 존재.
- upstream 지원 범위:
  - CPUs, pinctrl, GPIO
  - simple-framebuffer
  - pstore/ramoops
  - gpio-keys
  - microSD
  - touchscreen
- upstream에 없는 것:
  - PMIC (S2MPS17)
  - UFS
  - USB (DWC3/PHY)
  - display (DECON/DSIM)
  - audio (ABOX)
  - Wi-Fi (PCIe/BCM4361)
  - GPU (Panfrost power/clock)
  - modem, camera
- 즉 upstream만으로는 "minimal initramfs shell"까지가 한계.

### postmarketOS / Nura

- 공식 `samsung-dreamlte`는 downstream kernel (`linux-samsung-dream`, archived).
  mainline 아님.
- Nura wiki `User:Onny/Samsung Galaxy S8 (samsung-dreamlte)`에 out-of-tree
  `linux-postmarketos-exynos8895` 언급.
- pmaports MR !8355 `Draft: device-samsung-dream: new device`에
  `linux-postmarketos-exynos8895` aport 흔적.
- wiki.nura.eco는 Anubis bot protection으로 상세 페이지 직접 확인 제한.

## 5. dreamlte 하드웨어/부팅 사실 (SM-G950F 측정)

출처: `Floppikrob/ios-galaxy-s8`의 `DREAMLTE_PROGRESS.md` (2026-10-20) 및 공개 프로젝트들.

| 항목 | 값 |
|---|---|
| S-Boot BOOT partition | UFS `sda7` |
| USERDATA | UFS `sda24` |
| Framebuffer | `0xcc000000`, 1440×2960, XRGB8888 |
| DECON trigger | unmask `0x1281` → `0x12860070` |
| ramoops | `0x92000000`, 2 MiB (`console-ramoops-0`, `pmsg-ramoops-0`) |
| PSCI | 0.1; secondary CPU_ON silently fails → 초기 `cpus=1` 필요 가능 |
| UFS | S-Boot가 host를 켜두지만 device NOT READY; START STOP UNIT to W-LUN `0xD0`로 wake |
| TWRP | SM-G950F에서 사용 가능 |

**G950N 주의**: 위 값은 G950F 측정이다. G950N은 `heimdall print-pit`로
파티션 레이아웃을 먼저 확인할 것.

## 6. 부팅 체인과 플래시 루트

### 부팅 체인

```text
S-Boot (locked, 교체 불가)
  └─ boot.img (kernel 슬롯)
       └─ uniLoader
            ├─ PMIC LDO enable (S2MPS17)
            ├─ simplefb / DECON unlock
            └─ Image + dtb + initramfs
                 └─ Linux
```

### uniLoader `dreamlte_defconfig`

```text
CONFIG_POSITION_INDEPENDENT=y
CONFIG_EXYNOS_8895=y
CONFIG_EXYNOS_SPEEDY=y
CONFIG_SAMSUNG_DREAMLTE=y
CONFIG_TEXT_BASE=0x87000000
CONFIG_PAYLOAD_ENTRY=0x90000000
CONFIG_RAMDISK_ENTRY=0x84000000
```

- `board-dreamlte.c`: DECON trigger, S2MPS17 LDO2/LDO34/LDO35 설정, speedy
- 빌드: `make ARCH=aarch64 CROSS_COMPILE=aarch64-linux-gnu- dreamlte_defconfig && make`
- 결과물 `uniLoader`를 stock `boot.img` kernel 슬롯에 repack

### 플래시 루트 비교

| 루트 | BOOT | USERDATA | 자동화 | 비고 |
|---|---|---|---|---|
| Download mode + heimdall | 가능 | 실패 사례 (WSL2/usbipd) | 쉬움 | udev 권한 필요 |
| Download mode + samloader | 가능 | 실패 사례 | 쉬움 | Samsung FUS |
| Odin (Windows) | 가능 | 실패 사례 | 어려움 | AP tar |
| TWRP + adb dd | 가능 | **성공** | 보통 | 검증됨 (F) |
| SD card root | fallback | - | 쉬움 | UFS 미변경 |

### 로그 수집

- USB NCM: 폰 `172.16.42.1`, PC `172.16.42.2` → ssh/telnet
- 선택적 USB serial (CDC ACM): `/dev/ttyACM0`
- pstore/ramoops: `console-ramoops-0`, `pmsg-ramoops-0`
- SD p1 `s8-logs/` fallback (Smig0l initramfs)

## 7. G950N 차이/리스크

1. **모델**: G950N은 한국 Exynos 8895 모델. SoC/DTS는 동일(`dreamlte`)하지만
   modem band/CSC가 다름.
2. **stock boot.img 템플릿**: G950F 펌웨어 대신 **G950N 펌웨어**
   (KOO/SKC/KTC/LUC)에서 추출해야 안전. Samsung DTBH `extra` 섹션 크기가
   다를 수 있음.
3. **OEM unlock**: G950N에서 OEM unlock 가능 여부/상태 확인 필요.
4. **파티션 레이아웃**: `heimdall print-pit`로 BOOT/USERDATA 파티션명·크기 확인.
5. **Anti-rollback / bootloader version**: G950F 기준 자료와 다를 수 있음.
   첫 플래시 전 stock boot.img 백업 권장.
6. **EFS 백업**: IMEI/calibration data. 첫 부팅 전 백업 강력 권장.

## 8. 프로젝트에 대한 결론/권장 방향

### 베이스 선택지

- **A. `Smig0l` 참고 + 최소 이식 (추천)**
  - 이미 UFS/디스플레이/Wi-Fi/USB/GPU가 해결됨
  - 우리 리포에는 필요한 patch/DTS/스크립트만 가져오고 G950N boot.img로 검증
  - 단, 라이선스/출처 표기 필요
- **B. upstream + uniLoader에서 직접 최소 구성**
  - 이해도는 높지만 UFS/디스플레이/Wi-Fi를 다시 풀어야 함
  - "AI-driven test loop" 목표에는 과도한 비용
- **C. WawaOS 베이스**
  - 완제품에 가깝지만 G950F 전용이고 커스터마이즈 자유도가 낮음
  - 참고/벤치마크용으로 적합

### 권장

**A** — `Smig0l`의 patch/DTS/스크립트를 참고하되, 우리 리포에는 최소 조합만
가져오고 G950N `boot.img`로 검증. WawaOS는 두 번째 참고자료로 사용.

### 라이선스 메모

- Linux kernel + patch: GPL-2.0
- WawaOS repo: GPL-2.0 명시
- Smig0l repo: 라이선스 메타데이터 없음 → 코드/스크립트 재사용 전 확인 필요.
  아이디어/패치 참고는 가능.

## 9. 현재 환경 상태 (2026-12-10)

- Host: Debian 13 trixie, x86_64
- `aarch64-linux-gnu-gcc` 설치됨
- `heimdall` **v2.1.0 설치 확인** (`/usr/bin/heimdall`)
- `heimdall detect` → `Device detected`
- `lsusb`: `04e8:685d Samsung Electronics ... Download mode`
- udev 적용 완료 (2026-12-10):
  - `/etc/udev/rules.d/99-heimdall-samsung.rules` 설치됨
  - `/dev/bus/usb/001/002` → `root:plugdev`, `crw-rw----+`
  - 적용 명령:

    ```sh
    sudo cp udev/99-heimdall-samsung.rules /etc/udev/rules.d/
    sudo udevadm control --reload-rules
    sudo udevadm trigger --subsystem-match=usb
    ```

    임시 방편: `sudo chmod 666 /dev/bus/usb/001/002`
- **G950N PIT 읽기 성공** (`heimdall print-pit --no-reboot`)

### G950N 파티션 레이아웃 (PIT, 2026-12-10 측정)

- PIT header: entry 30개, `CPU/bootloader tag: LSI7420`, logic unit 4개
- UFS logical block size: **4096 B**
- Linux의 `sdaN` = PIT `Identifier` N (G950F 측정값과 동일한 규칙)

| Partition | Identifier | Start block | Start | Size |
|---|---|---|---|---|
| BOOT | 7 | 14336 | 56 MiB | 40 MiB |
| RECOVERY | 8 | 24576 | 96 MiB | 46 MiB |
| SYSTEM | 17 | 55168 | 215.5 MiB | 4.2 GiB |
| USERDATA | 24 | 1244544 | 4.75 GiB | remainder (`remained`) |

- BOOT=`sda7`, USERDATA=`sda24`는 Floppikrob의 SM-G950F 측정값과 일치한다.
  즉 G950N도 동일한 dreamlte 파티션 레이아웃을 쓴다.
- 단, `boot.img` 템플릿은 G950N stock 펌웨어에서 추출하는 것이 안전하다
  (DTBH `extra`/서명 trailer 차이 가능성).
- 원본 PIT 덤프: `/tmp/opencode/g950n-pit.txt` (임시, 필요 시 `docs/`에 보관)

### 리포지토리 구성 (2026-12-10)

- `linux/` — mainline Linux git submodule
  - URL: `https://kernel.googlesource.com/pub/scm/linux/kernel/git/torvalds/linux`
  - shallow (`--depth 1`), 현재 `07aa4b02b`
    (`Merge tag 'wq-for-7.4-rc6-fixes'`, 7.4-rc6 + fixes)
  - 최신으로 갱신: `git -C linux fetch --depth 1 origin master && git -C linux checkout FETCH_HEAD`
- `udev/99-heimdall-samsung.rules` — Samsung Download mode USB 권한
- `docs/` — 조사/설계 문서

## 10. 다음 단계

1. ~~udev 권한 수정 → `heimdall print-pit`로 G950N 파티션 확인~~ **완료**
2. ~~G950N stock firmware에서 `boot.img` 추출~~ **완료** (SKC DZE1,
   `out/stockfw/g950n-boot.img`)
3. ~~베이스 선택(A/B/C) 확정~~ **완료** (Smig0l 7.4-rc5 + 패치,
   2026-12-10)
4. ~~최소 부팅~~ **진행 중** — mainline + uniLoader + initramfs로 패널
   콘솔까지 성공 (2026-12-10). USB gadget/UFS root는 미해결.
   상세: `docs/02-bringup-log.md`
5. Debian rootfs: cloud image로 8 GiB 이미지 준비 완료 (`debian-root` 라벨),
   USERDATA 플래시 대기
6. AI-driven loop: BOOT=known-good 유지, RECOVERY=테스트 슬롯(shim+payload),
   WDT/PMU 상태 머신, 실패 시 자동 Download mode 복귀
   - PC orchestrator: detect → flash → reboot → log collect → test → report
   - 로그: USB NCM ssh, serial, pstore/ramoops
   - 실패 시 자동 복구: Download mode 재진입, stock boot.img 복원

## 11. 출처

- upstream DT:
  <https://github.com/torvalds/linux/blob/master/arch/arm64/boot/dts/exynos/exynos8895-dreamlte.dts>
- patch series:
  <https://patchew.org/linux/20240920154508.1618410-1-ivo.ivanov.ivanov1@gmail.com/>
- kernel.org releases: <https://www.kernel.org/releases.json>
- uniLoader: <https://github.com/ivoszbg/uniLoader>
- uniLoader dreamlte defconfig:
  <https://github.com/ivoszbg/uniLoader/blob/master/configs/dreamlte_defconfig>
- Smig0l: <https://github.com/Smig0l/exynos8895_dreamlte>
- WawaOS: <https://github.com/fozdemir22/wawaos-kernel>
- WawaOS XDA:
  <https://xdaforums.com/t/rom-beta-g950f-wawaos-independent-os-on-mainline-linux-7-3.4811661/>
- Floppikrob progress:
  <https://github.com/Floppikrob/ios-galaxy-s8/blob/main/DREAMLTE_PROGRESS.md>
- pmOS wiki:
  <https://wiki.postmarketos.org/wiki/Samsung_Galaxy_S8_(samsung-dreamlte)>
- Nura wiki (Anubis):
  <https://wiki.nura.eco/wiki/User:Onny/Samsung_Galaxy_S8_(samsung-dreamlte)>
- pmaports MR:
  <https://gitlab.postmarketos.org/postmarketOS/pmaports/-/merge_requests/8355>

## 12. 부록 — G950N stock firmware / boot.img 분석 (2026-12-10)

### 펌웨어

- samloader로 SKC CSC 다운로드 완료 (3.7 GB):
  `out/stockfw/G950N-SKC-G950NKSU5DZE1.zip`
- 버전: `G950NKSU5DZE1/G950NOKR5DZE1/G950NKOU5DUC1/G950NKSU5DZE1`
- AP tar에서 `boot.img.lz4` 추출 → `out/stockfw/g950n-boot.img` (37,380,384 B)
- 이 파일이 G950F 프로젝트들의 `repack/boot.img`에 해당하는 G950N 템플릿이다.

### boot.img 헤더 (Android bootimg v0, page 2048)

| 항목 | 값 |
|---|---|
| kernel | 31,193,264 B @ `0x10008000` |
| ramdisk | 5,037,763 B @ `0x11000000` |
| second | 0 (addr `0x10f00000`) |
| tags | `0x10000100` |
| name | `SRPPK29D005KU` |
| cmdline | 비어 있음 (S-Boot가 DT로 전달) |
| dt.img (구 포맷 offset 40) | `0x117900` = 1,144,832 B |
| os_version | Android 9.0.0 (2021-04) |
| trailer | `SEANDROIDENFORCE` 포함 |

- 커널 문자열: `4.4.111-21340847 ... #1 SMP PREEMPT Mon May 11 12:30:48 KST 2026`
- ramdisk: Android 9 `fstab.samsungexynos8895`
  - UFS: `/dev/block/platform/11120000.ufs/by-name/...`
  - `SYSTEM/CACHE/USERDATA/EFS/MISC/HIDDEN/PARAM/...` 이름 확인
  - microSD: `dwmmc2@11500000`, USB: `10c00000.dwc3`
- `dt.img`: Samsung DTBH, FDT 5개(보드 리비전별, 각 ~225 KB).
  첫 엔트리 모델: `Samsung DREAMLTE KOR rev01`.
  디컴파일: `out/stockfw/extract/dtb/dreamlte-kor-rev01.dts` (dtc).

### vendor DTB에서 확인한 레지스터 (shim에 사용)

| 블록 | 주소 | 비고 |
|---|---|---|
| PMU syscon | `0x16480000` (+`0x10000`) | `samsung,exynos8895-pmu` |
| PMU INFORM2 | `+0x0808` | `0x12345678` = software reset |
| PMU INFORM3 | `+0x080c` | `0x12345670 \| reason` (0x1 download, 0x4 recovery) |
| PMU SWRESET | `+0x0400` | bit 0 |
| PMU RESET_SEQ_CONFIG | `+0x0500` | DumpGPR bit 0, 리셋 전 정리 |
| WDT | `0x10060000` (+`0x100`) | `samsung,exynos8-wdt`, timeout 30 s |
| CMU_PERIS | `0x10010000` | WDT pclk gate `0x2088` / `0x208c` |
| UFS | `0x11120000` | host `0x200`, PHY `0x11110000` |

- `reboot { compatible = "exynos,reboot"; pmu_base = <0x16480000>; }` 노드도
  같은 DTB에 있어 WawaOS의 INFORM 메커니즘이 G950N에도 그대로 있음을 확인.
- mainline `clk-exynos8895.c`에 WDT gate 정의가 있어 shim에서 gate를 직접
  켤 수 있다 (`CLK_CON_GAT_GOUT_BLK_PERIS_UID_WDT_CLUSTER0_IPCLKPORT_PCLK`).
- microSD 슬롯은 이 기기의 SIM/microSD 트레이 파손으로 사용 불가 → 저장장치
  없는 설계(shim+payload를 한 이미지로 RECOVERY에 플래시)로 전환.
