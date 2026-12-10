# kexec experiment tools (2026-12-10)

Static arm64 helpers built against the kernel's nolibc, used for the kexec
experiments in `docs/02-bringup-log.md` section 5c.

```sh
L=out/reference/smig0l/linux
aarch64-linux-gnu-gcc -Os -static -nostdlib -fno-stack-protector \
  -include $L/tools/include/nolibc/nolibc.h -o kx tools/kexec/kx.c -lgcc
aarch64-linux-gnu-as -o swreset.o tools/kexec/swreset.S
aarch64-linux-gnu-objcopy -O binary swreset.o swreset.img
```

- `kx Image initrd "cmdline" [-l|-d]` — `kexec_file_load` + `reboot(KEXEC)`.
  `-l` loads only, `-d` loads only with `KEXEC_FILE_DEBUG` (segments in dmesg).
  Note: compute syscall arguments (e.g. `strlen`) before `_syscall()`; a
  function call inside its argument list clobbers the register variables.
- `swreset.S` — 88-byte Image-format payload that writes PMU SWRESET
  (0x16480400). Proves the CPU reaches the kexec payload.
- `wrap-uniloader.py` — adds an arm64 Image header to `out/uniLoader`.
- `kxl.c` — fixed-address `kexec_load`; needs `CONFIG_KEXEC=y` (currently
  only `CONFIG_KEXEC_FILE=y`), untested.

Transfer to the phone: `python3 -m http.server --bind 172.16.42.2`, then
`wget` from the initramfs telnet shell.
