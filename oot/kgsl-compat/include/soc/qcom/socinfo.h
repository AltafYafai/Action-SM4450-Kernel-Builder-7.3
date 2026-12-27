/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_SOCINFO_H
#define _KGSL_COMPAT_SOCINFO_H

#include <linux/soc/qcom/socinfo.h>

enum socinfo_part_type {
	SOCINFO_PART_GPU = 0,
};

#ifndef SOCINFO_FC_Y0
#define SOCINFO_FC_Y0		SOCINFO_FC_Yn(0)
#endif
#ifndef SOCINFO_FC_INT_RESERVE
#define SOCINFO_FC_INT_RESERVE	(SOCINFO_FC_INT_MAX + 1)
#endif
#ifndef SOCINFO_PCODE_UNKNOWN
#define SOCINFO_PCODE_UNKNOWN	SOCINFO_PC_UNKNOWN
#endif

static inline int socinfo_get_partinfo_chip_id(enum socinfo_part_type part)
{
	return 0;
}

static inline const char *socinfo_get_partinfo_part_name(enum socinfo_part_type part)
{
	return NULL;
}

static inline u32 socinfo_get_partinfo_vulkan_id(enum socinfo_part_type part)
{
	return 0;
}

static inline int socinfo_get_feature_code(void)
{
	return SOCINFO_FC_UNKNOWN;
}

static inline int socinfo_get_pcode(void)
{
	return SOCINFO_PCODE_UNKNOWN;
}

#endif
