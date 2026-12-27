/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_QCOM_DMA_MAPPING_H
#define _DISPLAY_COMPAT_QCOM_DMA_MAPPING_H

#include <linux/dma-mapping.h>

#ifndef DMA_ATTR_DELAYED_UNMAP
#define DMA_ATTR_DELAYED_UNMAP		0
#endif

#ifndef DMA_ATTR_QTI_SMMU_PROXY_MAP
#define DMA_ATTR_QTI_SMMU_PROXY_MAP	0
#endif

#endif
