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
| UFS rootfs 마운트 | ❌ 실패 — USERDATA에 Debian rootfs 아직 없음 (예상) |
| USB gadget (NCM/telnet) | ❌ 미동작 — 조사 중 |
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

initramfs에서 확인된 것:

- **UFS root 실패**: `UFS mount failed` 계열 메시지. USERDATA에 아직
  Debian rootfs와 `/etc/s8-ufs-root` 마커가 없으므로 예상된 결과다.
  (UFS 드라이버가 파티션을 찾았다는 신호일 수 있음 — 정확한 메시지 확인 필요)
- **USB gadget 없음**: 호스트 `lsusb`에 `1d6b:0104`가 나타나지 않고
  `usb0` 인터페이스도 없다. initramfs는 UDC를 최대 10초 기다린 뒤
  `usb: no UDC after 10 s`를 출력하고 넘어간다.
  - 확인 필요: 화면의 `---- USB report ----`에서 `udc:`, `phy driver:`,
    `dwc3 glue:`, deferred devices, dmesg usb 줄
- microSD가 없으므로 initramfs는 화면 로그 + (USB가 살아나면)
  `telnet 172.16.42.1` 상태로 머문다.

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
- 블루투스는 미착수.

## 8. 다음 단계

1. 화면의 USB report로 UDC/dwc3/PHY 상태 확인
2. USB gadget이 살아나면 `telnet 172.16.42.1`로 dmesg/UFS 상태 수집
3. USERDATA 데이터 보존 여부 확인 → Debian rootfs 플래시
4. fstab/cloud-init/WiFi 펌웨어 정리 후 switch_root, ssh 확인
5. M1/M2: PMU INFORM·scratch, WDT 스파이크
6. BOOT=known-good / RECOVERY=test 슬롯 + 자동 복구 루프

## 9. 산출물 위치 (커밋 제외)

```text
out/stockfw/G950N-SKC-G950NKSU5DZE1.zip       stock firmware
out/stockfw/g950n-boot.img                    G950N repack 템플릿
out/images/first-boot.img                     첫 부팅 이미지 (37,380,384 B)
out/rootfs/rootfs.ext4                        Debian 13.8, 8 GiB, label debian-root
out/reference/smig0l/                         참고 프로젝트 + 빌드 산출물
```
