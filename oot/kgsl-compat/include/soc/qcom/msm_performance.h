/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_MSM_PERFORMANCE_H
#define _KGSL_COMPAT_MSM_PERFORMANCE_H

#include <linux/types.h>

enum msm_perf_evt_client {
	MSM_PERF_GFX = 0,
};

enum msm_perf_evt_type {
	MSM_PERF_QUEUE = 0,
	MSM_PERF_SUBMIT,
	MSM_PERF_RETIRED,
};

static inline void msm_perf_events_update(enum msm_perf_evt_client client,
					  enum msm_perf_evt_type type,
					  u32 pid, u32 ctx_id,
					  u32 timestamp, bool eof)
{
}

#endif
