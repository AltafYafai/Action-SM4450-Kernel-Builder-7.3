/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_PAGEVEC_H
#define _KGSL_COMPAT_PAGEVEC_H

#include <linux/folio_batch.h>

#ifndef PAGEVEC_SIZE
#define PAGEVEC_SIZE FOLIO_BATCH_SIZE
#endif

#endif
