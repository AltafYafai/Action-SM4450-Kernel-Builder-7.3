/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_DCVS_H
#define _KGSL_COMPAT_DCVS_H

#include <linux/errno.h>
#include <linux/types.h>

enum dcvs_hw_type {
	DCVS_DDR = 0,
	DCVS_LLCC,
	DCVS_L3,
	DCVS_DDRQOS,
};

enum dcvs_path_type {
	DCVS_SLOW_PATH = 0,
	DCVS_FAST_PATH,
};

struct dcvs_freq {
	u32 ib;
	u32 ab;
	enum dcvs_hw_type hw_type;
};

static inline int qcom_dcvs_register_voter(const char *name,
					   enum dcvs_hw_type hw,
					   enum dcvs_path_type path)
{
	return -EOPNOTSUPP;
}

static inline void qcom_dcvs_unregister_voter(const char *name,
					      enum dcvs_hw_type hw,
					      enum dcvs_path_type path)
{
}

static inline int qcom_dcvs_hw_minmax_get(enum dcvs_hw_type hw,
					  u32 *min_freq, u32 *max_freq)
{
	return -EOPNOTSUPP;
}

static inline int qcom_dcvs_update_votes(const char *name,
					 struct dcvs_freq *votes,
					 u32 num_votes,
					 enum dcvs_path_type path)
{
	return -EOPNOTSUPP;
}

#endif
