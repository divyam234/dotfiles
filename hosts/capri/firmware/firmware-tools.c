// SPDX-License-Identifier: GPL-2.0-only
/*
 * Minimal Android LpMetadata linear table emitter and ath10k board-2.bin packer
 * for Motorola Capri read-only partition firmware staging.
 */
#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define LP_METADATA_GEOMETRY_MAGIC 0x616c4467U
#define LP_METADATA_GEOMETRY_OFFSET 4096U
#define LP_METADATA_GEOMETRY_SIZE 4096U
#define LP_METADATA_HEADER_MAGIC 0x414c5030U
#define LP_TARGET_TYPE_LINEAR 0U
#define LP_MAX_METADATA_SIZE (512U * 1024U)

#define ATH10K_BOARD_MAGIC "QCA-ATH10K-BOARD\0\0\0\0"
#define ATH10K_BOARD_MAGIC_LEN 20U
#define BD_IE_BOARD 0U
#define BD_IE_BOARD_NAME 0U
#define BD_IE_BOARD_DATA 1U

static uint16_t read_le16(const uint8_t *p)
{
	return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static uint32_t read_le32(const uint8_t *p)
{
	return (uint32_t)p[0] | ((uint32_t)p[1] << 8) |
	       ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static uint64_t read_le64(const uint8_t *p)
{
	return (uint64_t)read_le32(p) | ((uint64_t)read_le32(p + 4) << 32);
}

static void write_le32(uint8_t *p, uint32_t v)
{
	p[0] = (uint8_t)(v & 0xffU);
	p[1] = (uint8_t)((v >> 8) & 0xffU);
	p[2] = (uint8_t)((v >> 16) & 0xffU);
	p[3] = (uint8_t)((v >> 24) & 0xffU);
}

static int pread_full(int fd, uint8_t *buf, size_t len, off_t off)
{
	size_t done = 0;
	while (done < len) {
		ssize_t n = pread(fd, buf + done, len - done, off + (off_t)done);
		if (n < 0) {
			if (errno == EINTR)
				continue;
			return -1;
		}
		if (n == 0) {
			errno = EIO;
			return -1;
		}
		done += (size_t)n;
	}
	return 0;
}

static int write_full(int fd, const uint8_t *buf, size_t len)
{
	size_t done = 0;
	while (done < len) {
		ssize_t n = write(fd, buf + done, len - done);
		if (n < 0) {
			if (errno == EINTR)
				continue;
			return -1;
		}
		done += (size_t)n;
	}
	return 0;
}

/*
 * Emit a dmsetup linear table for <partition_name> inside <super_dev>.
 * Validates LpMetadataGeometry and LpMetadataHeader bounds and rejects
 * multi-block-device or non-linear extents.
 */
static int cmd_lp_table(const char *super_dev, const char *part_name, uint32_t slot_num)
{
	uint8_t geom[52];
	int fd = open(super_dev, O_RDONLY | O_CLOEXEC);
	if (fd < 0) {
		perror("open super");
		return 1;
	}

	if (pread_full(fd, geom, sizeof(geom), LP_METADATA_GEOMETRY_OFFSET) != 0) {
		if (pread_full(fd, geom, sizeof(geom),
			       LP_METADATA_GEOMETRY_OFFSET + LP_METADATA_GEOMETRY_SIZE) != 0) {
			perror("read LpMetadataGeometry");
			close(fd);
			return 1;
		}
	}

	uint32_t g_magic = read_le32(geom + 0);
	uint32_t g_size = read_le32(geom + 4);
	uint32_t max_meta_size = read_le32(geom + 40);
	uint32_t slot_count = read_le32(geom + 44);

	if (g_magic != LP_METADATA_GEOMETRY_MAGIC || g_size < sizeof(geom) ||
	    max_meta_size < 128 || max_meta_size > LP_MAX_METADATA_SIZE ||
	    slot_count == 0 || slot_count > 8) {
		fprintf(stderr, "invalid LpMetadataGeometry (magic=0x%08x)\n", g_magic);
		close(fd);
		return 1;
	}

	if (slot_num >= slot_count)
		slot_num = 0;

	off_t meta_off = (off_t)LP_METADATA_GEOMETRY_OFFSET +
			 (off_t)(2U * LP_METADATA_GEOMETRY_SIZE) +
			 (off_t)slot_num * (off_t)max_meta_size;

	uint8_t *meta = calloc(1, max_meta_size);
	if (!meta) {
		perror("calloc");
		close(fd);
		return 1;
	}

	if (pread_full(fd, meta, max_meta_size, meta_off) != 0) {
		perror("read LpMetadata slot");
		free(meta);
		close(fd);
		return 1;
	}
	close(fd);

	uint32_t h_magic = read_le32(meta + 0);
	uint16_t major = read_le16(meta + 4);
	uint32_t header_size = read_le32(meta + 8);
	uint32_t tables_size = read_le32(meta + 44);

	if (h_magic != LP_METADATA_HEADER_MAGIC || major != 10 ||
	    header_size < 128 || header_size > max_meta_size ||
	    tables_size > max_meta_size - header_size) {
		fprintf(stderr, "invalid LpMetadataHeader (magic=0x%08x major=%u)\n",
			h_magic, major);
		free(meta);
		return 1;
	}

	uint32_t p_off = read_le32(meta + 80);
	uint32_t p_num = read_le32(meta + 84);
	uint32_t p_esz = read_le32(meta + 88);
	uint32_t e_off = read_le32(meta + 92);
	uint32_t e_num = read_le32(meta + 96);
	uint32_t e_esz = read_le32(meta + 100);

	if (p_esz < 52 || e_esz < 24 ||
	    p_num > 256 || e_num > 4096 ||
	    (uint64_t)p_off + (uint64_t)p_num * p_esz > tables_size ||
	    (uint64_t)e_off + (uint64_t)e_num * e_esz > tables_size) {
		fprintf(stderr, "LpMetadata table descriptor out of bounds\n");
		free(meta);
		return 1;
	}

	const uint8_t *tables = meta + header_size;
	for (uint32_t i = 0; i < p_num; i++) {
		const uint8_t *pe = tables + p_off + i * p_esz;
		char name[37];
		memcpy(name, pe, 36);
		name[36] = '\0';
		if (strcmp(name, part_name) != 0)
			continue;

		uint32_t first_ext = read_le32(pe + 40);
		uint32_t num_ext = read_le32(pe + 44);
		if (num_ext == 0 || first_ext > e_num || num_ext > e_num - first_ext) {
			fprintf(stderr, "partition %s has invalid extent range\n", part_name);
			free(meta);
			return 1;
		}

		uint64_t logical_sector = 0;
		for (uint32_t j = 0; j < num_ext; j++) {
			const uint8_t *ee = tables + e_off + (first_ext + j) * e_esz;
			uint64_t num_sectors = read_le64(ee + 0);
			uint32_t target_type = read_le32(ee + 8);
			uint64_t target_data = read_le64(ee + 12);
			uint32_t target_source = read_le32(ee + 20);

			if (target_type != LP_TARGET_TYPE_LINEAR || target_source != 0 ||
			    num_sectors == 0) {
				fprintf(stderr, "partition %s has unsupported extent\n", part_name);
				free(meta);
				return 1;
			}

			printf("%" PRIu64 " %" PRIu64 " linear %s %" PRIu64 "\n",
			       logical_sector, num_sectors, super_dev, target_data);
			logical_sector += num_sectors;
		}

		free(meta);
		return 0;
	}

	fprintf(stderr, "logical partition %s not found in %s\n", part_name, super_dev);
	free(meta);
	return 1;
}

static int write_board_entry(int out_fd, const char *name, const uint8_t *data, size_t data_len)
{
	size_t name_len = strlen(name);
	size_t name_pad = (4U - (name_len % 4U)) % 4U;
	size_t data_pad = (4U - (data_len % 4U)) % 4U;
	size_t entry_len = 8U + name_len + name_pad + 8U + data_len + data_pad;
	uint8_t hdr[8];
	static const uint8_t zeros[4] = { 0, 0, 0, 0 };

	write_le32(hdr + 0, BD_IE_BOARD);
	write_le32(hdr + 4, (uint32_t)entry_len);
	if (write_full(out_fd, hdr, sizeof(hdr)) != 0)
		return -1;

	write_le32(hdr + 0, BD_IE_BOARD_NAME);
	write_le32(hdr + 4, (uint32_t)name_len);
	if (write_full(out_fd, hdr, sizeof(hdr)) != 0 ||
	    write_full(out_fd, (const uint8_t *)name, name_len) != 0 ||
	    write_full(out_fd, zeros, name_pad) != 0)
		return -1;

	write_le32(hdr + 0, BD_IE_BOARD_DATA);
	write_le32(hdr + 4, (uint32_t)data_len);
	if (write_full(out_fd, hdr, sizeof(hdr)) != 0 ||
	    write_full(out_fd, data, data_len) != 0 ||
	    write_full(out_fd, zeros, data_pad) != 0)
		return -1;

	return 0;
}

/*
 * Pack Motorola Capri's bdwlan_capri_ipa.bin into an ath10k board-2.bin
 * bundle matching both the Motorola_Capri DT variant and generic board_id=ff.
 */
static int cmd_pack_board2(const char *bdwlan_path, const char *out_path)
{
	int in_fd = open(bdwlan_path, O_RDONLY | O_CLOEXEC);
	if (in_fd < 0) {
		perror("open bdwlan");
		return 1;
	}

	struct stat st;
	if (fstat(in_fd, &st) != 0 || st.st_size <= 0 || st.st_size > 1024 * 1024) {
		fprintf(stderr, "invalid bdwlan size\n");
		close(in_fd);
		return 1;
	}

	size_t len = (size_t)st.st_size;
	uint8_t *buf = malloc(len);
	if (!buf) {
		perror("malloc");
		close(in_fd);
		return 1;
	}

	if (pread_full(in_fd, buf, len, 0) != 0) {
		perror("read bdwlan");
		free(buf);
		close(in_fd);
		return 1;
	}
	close(in_fd);

	int out_fd = open(out_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
	if (out_fd < 0) {
		perror("open board-2.bin");
		free(buf);
		return 1;
	}

	if (write_full(out_fd, (const uint8_t *)ATH10K_BOARD_MAGIC, ATH10K_BOARD_MAGIC_LEN) != 0 ||
	    write_board_entry(out_fd, "bus=snoc,qmi-board-id=ff,variant=Motorola_Capri", buf, len) != 0 ||
	    write_board_entry(out_fd, "bus=snoc,qmi-board-id=ff", buf, len) != 0) {
		perror("write board-2.bin");
		close(out_fd);
		free(buf);
		return 1;
	}

	close(out_fd);
	free(buf);
	return 0;
}

int main(int argc, char **argv)
{
	if (argc >= 4 && strcmp(argv[1], "lp-table") == 0) {
		uint32_t slot = 0;
		if (argc >= 5)
			slot = (uint32_t)strtoul(argv[4], NULL, 10);
		return cmd_lp_table(argv[2], argv[3], slot);
	}
	if (argc == 4 && strcmp(argv[1], "pack-board2") == 0)
		return cmd_pack_board2(argv[2], argv[3]);

	fprintf(stderr,
		"usage:\n"
		"  %s lp-table <super-dev> <logical-part-name> [metadata-slot]\n"
		"  %s pack-board2 <bdwlan.bin> <out-board-2.bin>\n",
		argv[0], argv[0]);
	return 2;
}
