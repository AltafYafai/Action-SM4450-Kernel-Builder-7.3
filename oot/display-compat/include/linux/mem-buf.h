/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_MEM_BUF_H
#define _DISPLAY_COMPAT_MEM_BUF_H

#include <linux/dma-buf.h>
#include <linux/slab.h>
#include <soc/qcom/secure_buffer.h>

/*
 * Bring-up shim without Gunyah/mem-buf: treat all dma-bufs as exclusive HLOS
 * non-secure buffers so msm_fb and msm_gem_prime proceed cleanly and kfree()
 * the returned arrays.
 */
static inline int mem_buf_dma_buf_copy_vmperm(struct dma_buf *dmabuf,
					      int **vmid_list,
					      int **perms_list,
					      int *nelems)
{
	int *vmids, *perms;

	if (!vmid_list || !perms_list || !nelems)
		return -EINVAL;

	vmids = kmalloc(sizeof(*vmids), GFP_KERNEL);
	if (!vmids)
		return -ENOMEM;
	perms = kmalloc(sizeof(*perms), GFP_KERNEL);
	if (!perms) {
		kfree(vmids);
		return -ENOMEM;
	}

	vmids[0] = VMID_HLOS;
	perms[0] = PERM_READ | PERM_WRITE;
	*vmid_list = vmids;
	*perms_list = perms;
	*nelems = 1;
	return 0;
}

static inline bool mem_buf_dma_buf_exclusive_owner(struct dma_buf *dmabuf)
{
	return true;
}

#endif
