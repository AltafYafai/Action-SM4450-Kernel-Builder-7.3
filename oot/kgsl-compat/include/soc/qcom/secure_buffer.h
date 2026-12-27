/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _KGSL_COMPAT_SECURE_BUFFER_H
#define _KGSL_COMPAT_SECURE_BUFFER_H

#include <linux/errno.h>
#include <linux/firmware/qcom/qcom_scm.h>
#include <linux/scatterlist.h>

#ifndef VMID_HLOS
#define VMID_HLOS	QCOM_SCM_VMID_HLOS
#endif
#ifndef VMID_CP_PIXEL
#define VMID_CP_PIXEL	QCOM_SCM_VMID_CP_PIXEL
#endif
#ifndef PERM_READ
#define PERM_READ	QCOM_SCM_PERM_READ
#endif
#ifndef PERM_WRITE
#define PERM_WRITE	QCOM_SCM_PERM_WRITE
#endif
#ifndef PERM_EXEC
#define PERM_EXEC	QCOM_SCM_PERM_EXEC
#endif

static inline int hyp_assign_table(struct sg_table *table,
				   u32 *source_vm_list, int source_nelems,
				   int *dest_vmids, int *dest_perms,
				   int dest_nelems)
{
	return -EOPNOTSUPP;
}

#endif
