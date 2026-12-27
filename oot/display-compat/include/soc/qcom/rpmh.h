/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_RPMH_H
#define _DISPLAY_COMPAT_RPMH_H

#include_next <soc/qcom/rpmh.h>

static inline int rpmh_mode_solver_set(const struct device *dev, bool enable)
{
	return 0;
}

static inline int rpmh_write_sleep_and_wake(const struct device *dev)
{
	return 0;
}

#endif
