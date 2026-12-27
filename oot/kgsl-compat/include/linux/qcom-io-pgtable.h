/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_QCOM_IO_PGTABLE_H
#define _KGSL_COMPAT_QCOM_IO_PGTABLE_H

#include <linux/io-pgtable.h>

struct qcom_io_pgtable_info {
	struct io_pgtable_cfg cfg;
};

#endif
