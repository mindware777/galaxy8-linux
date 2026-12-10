	.text
	.globl _start
_start:
	b	code			/* arm64 Image header (64 bytes) */
	.long	0
	.quad	0			/* text_offset */
	.quad	0x200000		/* image_size */
	.quad	0xa			/* flags: LE, 4K, anywhere */
	.quad	0, 0, 0
	.ascii	"ARM\x64"
	.long	0
code:
	movz	x1, #0x0400
	movk	x1, #0x1648, lsl #16	/* PMU SWRESET 0x16480400 */
	mov	w2, #1
	str	w2, [x1]
1:	wfi
	b	1b
