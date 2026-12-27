/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_QCOM_IOMMU_UTIL_H
#define _KGSL_COMPAT_QCOM_IOMMU_UTIL_H

#include <linux/errno.h>
#include <linux/iommu.h>
#include <linux/qcom-io-pgtable.h>

enum qcom_iommu_fault_model {
	QCOM_IOMMU_FAULT_MODEL_DEFAULT = 0,
	QCOM_IOMMU_FAULT_MODEL_NON_FATAL,
	QCOM_IOMMU_FAULT_MODEL_NO_STALL,
};

static inline int qcom_iommu_get_context_bank_nr(struct iommu_domain *domain)
{
	return -ENODEV;
}

static inline int qcom_iommu_get_asid_nr(struct iommu_domain *domain)
{
	return -ENODEV;
}

static inline int qcom_iommu_set_fault_model(struct iommu_domain *domain,
					     enum qcom_iommu_fault_model model)
{
	return -EOPNOTSUPP;
}

static inline int qcom_iommu_set_secure_vmid(struct iommu_domain *domain,
					     int vmid)
{
	return -EOPNOTSUPP;
}

#endif
