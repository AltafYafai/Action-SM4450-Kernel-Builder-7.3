/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_QCOM_IOMMU_UTIL_H
#define _DISPLAY_COMPAT_QCOM_IOMMU_UTIL_H

#include_next <linux/qcom-iommu-util.h>

enum qcom_iommu_sid_switch_op {
	SID_ACQUIRE = 0,
	SID_RELEASE,
};

/*
 * Display bring-up shims for vendor-only ARM SMMU helpers not present in
 * mainline 7.3; audited against apps_smmu DT configuration before flashing.
 */
static inline int qcom_iommu_sid_switch(struct device *dev,
					enum qcom_iommu_sid_switch_op op)
{
	return 0;
}

static inline int qcom_iommu_enable_s1_translation(struct iommu_domain *domain)
{
	return 0;
}

#endif
