/* kx: kexec_file_load <Image> <initrd> <cmdline> then reboot into it */
#include <linux/kexec.h>
#include <linux/reboot.h>
int main(int argc, char **argv)
{
	int k, i;
	long r;
	if (argc < 4) { printf("usage: kx Image initrd cmdline [-l]\n"); return 1; }
	k = _syscall(__NR_openat, AT_FDCWD, argv[1], O_RDONLY, 0);
	i = _syscall(__NR_openat, AT_FDCWD, argv[2], O_RDONLY, 0);
	printf("fds %d %d\n", k, i);
	if (k < 0 || i < 0) { printf("open failed\n"); return 1; }
	long len = strlen(argv[3]) + 1;
	r = _syscall(__NR_kexec_file_load, k, i, len, argv[3], (argc > 4 && argv[4][1] == 'd') ? 8 : 0);
	if (r) errno = -r;
	if (r) { printf("kexec_file_load: %ld errno %d\n", r, errno); return 1; }
	printf("kexec loaded\n");
	if (argc > 4) return 0;	/* -l / -d (debug): load only */
	syscall(__NR_sync);
	r = syscall(__NR_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_KEXEC, 0);
	printf("reboot(KEXEC): %ld errno %d\n", r, errno);
	return 1;
}
