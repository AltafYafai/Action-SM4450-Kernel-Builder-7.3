// SPDX-License-Identifier: GPL-2.0
/* Test builds only: copy the kernel log to an empty, pre-marked area of the rawdump partition. */
#include <linux/bio.h>
#include <linux/blkdev.h>
#include <linux/delay.h>
#include <linux/init.h>
#include <linux/kmsg_dump.h>
#include <linux/kthread.h>
#include <linux/mm.h>
#include <linux/string.h>

#define K73_BASE	(150ULL << 20)		/* header block */
#define K73_SLOTS	8
#define K73_SLOT_SZ	(4ULL << 20)
#define K73_MAGIC	"K73LOG01"
#define K73_BUF		65536

static int k73_io(struct block_device *bdev, void *buf, loff_t off, unsigned int len, blk_opf_t op)
{
	struct bio_vec bv;
	struct bio bio;
	int ret;

	bio_init(&bio, bdev, &bv, 1, op);
	bio.bi_iter.bi_sector = off >> 9;
	__bio_add_page(&bio, virt_to_page(buf), len, offset_in_page(buf));
	ret = submit_bio_wait(&bio);
	bio_uninit(&bio);
	return ret;
}

static int k73_match(struct device *dev, const void *data)
{
	struct block_device *bdev = dev_to_bdev(dev);

	return bdev->bd_meta_info && !strcmp(bdev->bd_meta_info->volname, data);
}

static int k73_thread(void *unused)
{
	struct kmsg_dump_iter iter;
	struct block_device *bdev;
	struct file *f = NULL;
	static char line[1024];
	unsigned int fill = 0;
	loff_t base, pos = 0;
	size_t len;
	char *buf;
	u32 *cnt;
	int i;

	for (i = 0; i < 2400 && !f; i++) {
		struct device *dev = class_find_device(&block_class, NULL, "rawdump", k73_match);

		if (dev) {
			f = bdev_file_open_by_dev(dev->devt, BLK_OPEN_READ | BLK_OPEN_WRITE, NULL, NULL);
			put_device(dev);
			if (IS_ERR(f))
				f = NULL;
		}
		if (!f)
			msleep(50);
	}
	if (!f) {
		pr_emerg("k73log: no rawdump\n");
		return 0;
	}
	bdev = file_bdev(f);
	buf = (char *)__get_free_pages(GFP_KERNEL | __GFP_ZERO, get_order(K73_BUF));
	if (!buf || bdev_nr_bytes(bdev) < K73_BASE + PAGE_SIZE + K73_SLOTS * K73_SLOT_SZ)
		return 0;
	if (k73_io(bdev, buf, K73_BASE, 4096, REQ_OP_READ) || memcmp(buf, K73_MAGIC, 8)) {
		pr_emerg("k73log: no marker, not writing\n");
		return 0;
	}
	cnt = (u32 *)(buf + 8);
	base = K73_BASE + (1 << 20) + (loff_t)(*cnt % K73_SLOTS) * K73_SLOT_SZ;
	pr_emerg("k73log: boot %u\n", *cnt);
	(*cnt)++;
	k73_io(bdev, buf, K73_BASE, 4096, REQ_OP_WRITE | REQ_SYNC | REQ_FUA);
	memset(buf, 0, K73_BUF);
	kmsg_dump_rewind(&iter);
	iter.cur_seq = 0;

	while (pos + K73_BUF <= K73_SLOT_SZ) {
		bool dirty = false, full = false;

		while (kmsg_dump_get_line(&iter, false, line, sizeof(line), &len)) {
			if (!len)
				continue;
			memcpy(buf + fill, line, len);
			fill += len;
			dirty = true;
			if (fill + sizeof(line) > K73_BUF) {
				full = true;
				break;
			}
		}
		if (dirty)
			k73_io(bdev, buf, base + pos, K73_BUF, REQ_OP_WRITE | REQ_SYNC | REQ_FUA);
		if (full) {
			pos += K73_BUF;
			fill = 0;
			memset(buf, 0, K73_BUF);
			continue;
		}
		msleep(200);
	}
	return 0;
}
