// SPDX-License-Identifier: GPL-2.0-only
#define _POSIX_C_SOURCE 200809L

#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void put_le16(uint8_t *p, uint16_t v)
{
	p[0] = (uint8_t)(v & 0xffU);
	p[1] = (uint8_t)((v >> 8) & 0xffU);
}

static void put_le32(uint8_t *p, uint32_t v)
{
	p[0] = (uint8_t)(v & 0xffU);
	p[1] = (uint8_t)((v >> 8) & 0xffU);
	p[2] = (uint8_t)((v >> 16) & 0xffU);
	p[3] = (uint8_t)((v >> 24) & 0xffU);
}

static void put_le64(uint8_t *p, uint64_t v)
{
	put_le32(p, (uint32_t)(v & 0xffffffffULL));
	put_le32(p + 4, (uint32_t)(v >> 32));
}

int main(void)
{
	char super_path[] = "/tmp/capri-super-test.XXXXXX";
	int fd = mkstemp(super_path);
	assert(fd >= 0);

	/* Build synthetic super image header with LpMetadataGeometry at 0x1000 and slot 0 at 0x3000. */
	size_t img_len = 0x5000;
	uint8_t *img = calloc(1, img_len);
	assert(img != NULL);

	put_le32(img + 0x1000 + 0, 0x616c4467U);
	put_le32(img + 0x1000 + 4, 52U);
	put_le32(img + 0x1000 + 40, 4096U);
	put_le32(img + 0x1000 + 44, 2U);
	put_le32(img + 0x1000 + 48, 4096U);

	uint8_t *hdr = img + 0x3000;
	put_le32(hdr + 0, 0x414c5030U);
	put_le16(hdr + 4, 10U);
	put_le16(hdr + 6, 0U);
	put_le32(hdr + 8, 128U);
	put_le32(hdr + 44, 52U + 24U);
	/* partitions descriptor: off=0, num=1, entry_size=52 */
	put_le32(hdr + 80, 0U);
	put_le32(hdr + 84, 1U);
	put_le32(hdr + 88, 52U);
	/* extents descriptor: off=52, num=1, entry_size=24 */
	put_le32(hdr + 92, 52U);
	put_le32(hdr + 96, 1U);
	put_le32(hdr + 100, 24U);

	uint8_t *part = hdr + 128;
	memcpy(part, "vendor_a", 8);
	put_le32(part + 36, 1U);
	put_le32(part + 40, 0U);
	put_le32(part + 44, 1U);

	uint8_t *ext = part + 52;
	put_le64(ext + 0, 1516736ULL);
	put_le32(ext + 8, 0U);
	put_le64(ext + 12, 2947064ULL);
	put_le32(ext + 20, 0U);

	assert(write(fd, img, img_len) == (ssize_t)img_len);
	close(fd);
	free(img);

	char cmd[512];
	snprintf(cmd, sizeof(cmd), "./capri-firmware-tools lp-table %s vendor_a", super_path);
	FILE *fp = popen(cmd, "r");
	assert(fp != NULL);
	char line[256] = { 0 };
	assert(fgets(line, sizeof(line), fp) != NULL);
	assert(pclose(fp) == 0);
	unlink(super_path);

	char expected[256];
	snprintf(expected, sizeof(expected), "0 1516736 linear %s 2947064\n", super_path);
	assert(strcmp(line, expected) == 0);

	/* Test board-2.bin packing layout and alignment. */
	char bdwlan_path[] = "/tmp/capri-bdwlan.XXXXXX";
	char board2_path[] = "/tmp/capri-board2.XXXXXX";
	int bfd = mkstemp(bdwlan_path);
	int ofd = mkstemp(board2_path);
	assert(bfd >= 0 && ofd >= 0);
	close(ofd);

	uint8_t payload[6] = { 1, 2, 3, 4, 5, 6 };
	assert(write(bfd, payload, sizeof(payload)) == (ssize_t)sizeof(payload));
	close(bfd);

	snprintf(cmd, sizeof(cmd), "./capri-firmware-tools pack-board2 %s %s", bdwlan_path, board2_path);
	assert(system(cmd) == 0);

	FILE *bf = fopen(board2_path, "rb");
	assert(bf != NULL);
	uint8_t out[256];
	size_t n = fread(out, 1, sizeof(out), bf);
	fclose(bf);
	unlink(bdwlan_path);
	unlink(board2_path);

	/* 20 magic + (8 + 8 + 48 + 8 + 8) + (8 + 8 + 24 + 8 + 8) = 156 bytes */
	assert(n == 156U);
	assert(memcmp(out, "QCA-ATH10K-BOARD\0\0\0\0", 20) == 0);
	return 0;
}
