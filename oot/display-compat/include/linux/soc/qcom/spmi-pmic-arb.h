/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_SPMI_PMIC_ARB_H
#define _DISPLAY_COMPAT_SPMI_PMIC_ARB_H

#include <linux/device.h>
#include <linux/errno.h>
#include <linux/ioport.h>

static inline int spmi_pmic_arb_map_address(struct device *dev, u32 sid_addr,
					    struct resource *res)
{
	return -ENODEV;
}

#endif
