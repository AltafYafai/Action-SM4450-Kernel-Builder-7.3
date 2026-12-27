/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_QCOM_IO_PGTABLE_H
#define _KGSL_COMPAT_QCOM_IO_PGTABLE_H

#include <linux/io-pgtable.h>
#include <linux/iommu.h>

#ifndef QCOM_ARM_64_LPAE_S1
#define QCOM_ARM_64_LPAE_S1 ARM_64_LPAE_S1
#endif

#ifndef IO_PGTABLE_QUIRK_QCOM_USE_LLC_NWA
#define IO_PGTABLE_QUIRK_QCOM_USE_LLC_NWA 0
#endif

#ifndef IOMMU_SYS_CACHE_NWA
#define IOMMU_SYS_CACHE_NWA 0
#endif

struct qcom_io_pgtable_info {
	struct io_pgtable_cfg cfg;
};

static inline struct io_pgtable_ops *
qcom_alloc_io_pgtable_ops(enum io_pgtable_fmt fmt,
			  struct qcom_io_pgtable_info *info, void *cookie)
{
	return alloc_io_pgtable_ops(fmt, &info->cfg, cookie);
}

static inline void qcom_free_io_pgtable_ops(struct io_pgtable_ops *ops)
{
	free_io_pgtable_ops(ops);
}

#endif
