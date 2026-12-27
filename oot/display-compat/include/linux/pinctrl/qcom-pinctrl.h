/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_QCOM_PINCTRL_H
#define _DISPLAY_COMPAT_QCOM_PINCTRL_H

#include <linux/ioport.h>
#include <linux/types.h>

static inline bool msm_gpio_get_pin_address(unsigned int gpio,
					    struct resource *res)
{
	return false;
}

#endif
