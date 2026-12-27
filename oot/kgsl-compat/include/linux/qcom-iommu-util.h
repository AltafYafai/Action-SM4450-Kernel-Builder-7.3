/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_QCOM_IOMMU_UTIL_H
#define _KGSL_COMPAT_QCOM_IOMMU_UTIL_H

#include <linux/bits.h>
#include <linux/errno.h>
#include <linux/iommu.h>
#include <linux/qcom-io-pgtable.h>

/*
 * Vendor fault-type flags removed in mainline 7.3 include/linux/iommu.h.
 * Assigned distinct powers of two above IOMMU_FAULT_WRITE (0x1) so
 * kgsl_iommu.c pf_types[ilog2(...)] indexing stays disjoint from READ(0)/WRITE(1).
 */
#ifndef IOMMU_FAULT_TRANSLATION
#define IOMMU_FAULT_TRANSLATION		BIT(2)
#endif
#ifndef IOMMU_FAULT_PERMISSION
#define IOMMU_FAULT_PERMISSION		BIT(3)
#endif
#ifndef IOMMU_FAULT_EXTERNAL
#define IOMMU_FAULT_EXTERNAL		BIT(4)
#endif
#ifndef IOMMU_FAULT_TRANSACTION_STALLED
#define IOMMU_FAULT_TRANSACTION_STALLED	BIT(5)
#endif

enum qcom_iommu_fault_model {
	QCOM_IOMMU_FAULT_MODEL_DEFAULT = 0,
	QCOM_IOMMU_FAULT_MODEL_NON_FATAL,
	QCOM_IOMMU_FAULT_MODEL_NO_STALL,
};

extern int qcom_iommu_get_context_bank_nr(struct iommu_domain *domain);
extern int qcom_iommu_get_asid_nr(struct iommu_domain *domain);
extern int qcom_iommu_set_fault_model(struct iommu_domain *domain,
				      unsigned int model);
extern int qcom_iommu_set_secure_vmid(struct iommu_domain *domain, int vmid);

/* Bring-up: keep normal TLB maintenance active across GPU slumber transitions. */
static inline void qcom_skip_tlb_management(struct device *dev, bool skip)
{
}

#endif
