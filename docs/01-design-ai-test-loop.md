# AI-driven test loop — 설계

- 상태: 2026-12-10 사용자 승인 (BOOT=known-good, RECOVERY=테스트)
- 대상: SM-G950N (dreamlte, Exynos 8895), microSD 없음(트레이 파손), USB만 사용
- 관련: `README.md`, `docs/00-research-dreamlte-mainline.md`

## 목표

PC가 테스트 커널을 빌드 → 플래시 → 재부팅 → 로그 수집 → 판정하는 루프를
사람 개입 없이 돌린다. 커널이 완전히 죽어도 다음 반복으로 자동 복귀한다.

## 제약

- S-Boot는 교체 불가. BOOT 파티션을 기본으로 부팅하고, 지시가 있을 때만
  RECOVERY/Download mode로 간다.
- 플래시는 BOOT/RECOVERY만. BOOTLOADER/BOTA*/PIT/EFS/CM은 절대 건드리지 않는다.
- serial 콘솔 없음. 로그는 USB NCM(ssh), pstore/ramoops, 화면 콘솔.
- microSD 사용 불가.
- shim에 UFS/SD 저장장치 드라이버를 넣지 않는다.

## 구조

```text
PC orchestrator
  ├─ build test Image + dtb + initramfs
  ├─ pack RECOVERY image = shim + payload (uniLoader 방식 embed)
  ├─ heimdall flash --RECOVERY
  ├─ known-good(conductor)에 USB로 "다음 테스트" 지시
  └─ 로그 수집/판정, 실패 시 heimdall --wait로 Download mode 포획

BOOT (known-good conductor, 테스트가 덮어쓰지 않음)
  └─ mainline Linux + initramfs agent (이후 Debian rootfs)
       └─ reboot recovery  (PMU INFORM3 = 0x12345674 + SWRESET)

RECOVERY (테스트 슬롯, 1회성)
  └─ boot.img = shim(uniLoader fork) + Image + dtb + initramfs
       ├─ PMU scratch에 "시도 중(dirty)" 기록
       ├─ Exynos WDT(0x10060000) arm
       └─ payload로 점프
            ├─ 성공: 테스트 OS가 PC와 핸드셰이크 후 "clean" 기록
            └─ 실패/행: WDT 리셋
                 ├─ S-Boot가 BOOT(known-good)로 복귀 (INFORM 1회성)
                 └─ RECOVERY로 다시 오면 shim이 dirty를 보고
                    INFORM3=download(0x1) + SWRESET → Download mode
```

## 상태 머신 (PMU scratch)

| 진입 시 상태 | 동작 |
|---|---|
| clean / 초기값 | dirty 기록 → WDT arm → payload 점프 |
| dirty (직전 시도 실패) | INFORM3=download → SWRESET → Download mode |

- 테스트 OS는 PC 핸드셰이크(로그/ssh 확인) 후에만 clean을 기록한다.
- 핸드셰이크 전에는 WDT를 계속 service한다.
- scratch 레지스터는 스파이크로 확정한다 (INFORM0/1 또는 spare GPR 후보).

## 하드웨어 근거 (G950N vendor DTB)

| 블록 | 주소 | 비고 |
|---|---|---|
| PMU | `0x16480000` | INFORM2 `+0x808`, INFORM3 `+0x80c`, SWRESET `+0x400` |
| PMU RST_STAT | `+0x404` | exynos7 WDT reset bit 23 (8895 확인 필요) |
| PMU WDT mask | `+0x40c` | reset request mask (exynos7 bit 23) |
| WDT | `0x10060000` | `samsung,exynos8-wdt`, timeout 30 s |
| CMU_PERIS | `0x10010000` | WDT pclk gate `0x2088`/`0x208c` |
| UFS | `0x11120000` | conductor/Debian용 (shim에는 불필요) |

## 마일스톤

- **M0** 참고 빌드(mainline 7.4-rc5 + 패치 + initramfs)로 수동 첫 부팅.
  G950N stock boot.img 템플릿에 repack, 화면 콘솔/로그 확인.
- **M1** PMU 스파이크: INFORM3 recovery/download 실제 동작, 1회성 여부,
  scratch 지속성.
- **M2** WDT arm/리셋 스파이크 (clock gate + reset mask).
- **M3** shim(uniLoader fork)에 payload + 상태 머신 + WDT 통합.
- **M4** conductor agent + PC orchestrator 루프 완성.
- **M5** Debian rootfs를 UFS에 설치 (TWRP 또는 native Download mode).
  rootfs는 debootstrap 대신 Debian 공식 cloud 이미지의 rootfs tar.xz를
  사용한다 (`debian-13-genericcloud-arm64.tar.xz`). `fakeroot`로 root 소유권을
  유지한 채 추출하고 `mkfs.ext4 -d`로 USERDATA 이미지를 만들어 heimdall로
  플래시한다. cloud-init은 비활성화하고 자체 init/agent로 대체한다.

## 열린 질문

1. G950N S-Boot가 INFORM3 reason 0x1/0x4를 실제로 따르는가.
2. S-Boot가 INFORM을 소비/클리어하는가. WDT 리셋 후 어느 파티션으로 가는가.
3. bare-metal에서 WDT gate/mask를 켤 수 있는가.
4. PMU scratch가 warm reset 후 유지되는가.
5. RECOVERY 재pack 이미지가 서명 검증 없이 부팅되는가 (unlocked 전제).

## 리스크 / 완화

- WDT를 못 켜면 조기 행에서 자동 복귀 불가 → M2를 최우선 스파이크로.
  실패 시 차선책: BOOT에 shim+payload를 통째로 플래시하는 단순 구조.
- 플래시 중단으로 RECOVERY 이미지 손상 → BOOT는 그대로라 정상 부팅 가능.
- BOOT 이미지 손상 → 키 콤보로 Download mode, stock boot.img 복원.
