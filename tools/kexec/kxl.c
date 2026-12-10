/* kxl: kexec_load one raw blob at a fixed physical address and jump to it */
#include <linux/kexec.h>
#include <linux/reboot.h>
static char buf[64 << 20];
int main(int argc, char **argv)
{
	struct kexec_segment seg;
	unsigned long addr;
	long n, tot = 0, r;
	int fd;
	if (argc < 3) { printf("usage: kxl blob hexaddr [-l]\n"); return 1; }
	addr = strtoul(argv[2], NULL, 16);
	fd = _syscall(__NR_openat, AT_FDCWD, argv[1], O_RDONLY, 0);
	if (fd < 0) { printf("open failed\n"); return 1; }
	while ((n = _syscall(__NR_read, fd, buf + tot, sizeof(buf) - tot)) > 0)
		tot += n;
	seg.buf = buf;
	seg.bufsz = tot;
	seg.mem = (void *)addr;
	seg.memsz = (tot + 0xfff) & ~0xfffUL;
	printf("blob %ld bytes -> %lx\n", tot, addr);
	r = _syscall(__NR_kexec_load, addr, 1UL, &seg, 0UL);
	if (r) { printf("kexec_load: %ld\n", r); return 1; }
	printf("kexec loaded\n");
	if (argc > 3) return 0;
	_syscall(__NR_sync);
	r = _syscall(__NR_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_KEXEC, 0);
	printf("reboot(KEXEC): %ld\n", r);
	return 1;
}
