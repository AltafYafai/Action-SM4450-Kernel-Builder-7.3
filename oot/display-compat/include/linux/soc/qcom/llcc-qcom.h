/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_LLCC_QCOM_H
#define _DISPLAY_COMPAT_LLCC_QCOM_H

#include_next <linux/soc/qcom/llcc-qcom.h>

struct llcc_staling_mode_params {
	u32 reserved;
};

static inline int llcc_configure_staling_mode(struct llcc_slice_desc *desc,
					      struct llcc_staling_mode_params *params)
{
	return 0;
}

static inline void llcc_notif_staling_inc_counter(struct llcc_slice_desc *desc)
{
}

#endif
