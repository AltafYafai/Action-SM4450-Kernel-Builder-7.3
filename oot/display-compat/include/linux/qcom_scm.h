/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_QCOM_SCM_H
#define _DISPLAY_COMPAT_QCOM_SCM_H

#include_next <linux/qcom_scm.h>
#include <linux/errno.h>
#include <linux/types.h>

static inline int qcom_scm_mem_protect_sd_ctrl(u32 devid, phys_addr_t mem_addr,
					       u64 mem_size, u32 vmid)
{
	return -EOPNOTSUPP;
}

#endif
