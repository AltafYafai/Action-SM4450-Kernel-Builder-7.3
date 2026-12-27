/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_MSM_SYSSTATS_H
#define _KGSL_COMPAT_MSM_SYSSTATS_H

#include <linux/types.h>

static inline int sysstats_register_kgsl_stats_cb(u64 (*cb)(pid_t pid))
{
	return 0;
}

static inline void sysstats_unregister_kgsl_stats_cb(void)
{
}

#endif
