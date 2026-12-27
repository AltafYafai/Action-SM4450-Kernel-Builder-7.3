/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_MINIDUMP_H
#define _KGSL_COMPAT_MINIDUMP_H

#include <linux/errno.h>
#include <linux/types.h>

struct md_region {
	char name[32];
	u32 id;
	u64 virt_addr;
	u64 phys_addr;
	u64 size;
};

struct va_md_entry {
	char name[32];
	u64 vaddr;
	u64 size;
};

static inline bool msm_minidump_enabled(void)
{
	return false;
}

static inline int msm_minidump_add_region(const struct md_region *entry)
{
	return -EOPNOTSUPP;
}

static inline int msm_minidump_remove_region(const struct md_region *entry)
{
	return -EOPNOTSUPP;
}

#endif
