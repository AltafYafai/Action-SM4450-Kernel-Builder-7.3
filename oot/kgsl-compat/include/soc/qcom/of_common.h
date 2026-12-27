/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_OF_COMMON_H
#define _KGSL_COMPAT_OF_COMMON_H

#include <linux/errno.h>
#include <linux/of.h>
#include <linux/printk.h>

static inline int of_fdt_get_ddrtype(void)
{
	struct device_node *np;
	u32 ddr = 0;
	int ret = -ENODEV;

	np = of_find_node_by_path("/memory");
	if (np) {
		if (!of_property_read_u32(np, "ddr_device_type", &ddr))
			ret = (int)ddr;
		of_node_put(np);
	}
	if (ret < 0)
		pr_warn_once("kgsl_compat: /memory ddr_device_type not found\n");
	return ret;
}

#endif
