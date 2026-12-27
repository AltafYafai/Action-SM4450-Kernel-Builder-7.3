/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_H
#define _DISPLAY_COMPAT_H

#if defined(__KERNEL__) && !defined(__ASSEMBLY__)

#include <linux/errno.h>
#include <linux/of_device.h>
#include <linux/string.h>
#include <linux/timer.h>
#include <linux/types.h>
#include <linux/vmalloc.h>
#include <drm/drm_print.h>

struct device;

/*
 * strlcpy was removed in Linux 6.8; display-drivers callers discard the return
 * value, so route to sized_strscpy() to avoid implicit declarations.
 */
#ifndef strlcpy
#define strlcpy(dst, src, size)	sized_strscpy((dst), (src), (size))
#endif

/* del_timer_sync() was renamed to timer_delete_sync() in Linux 6.15. */
#ifndef del_timer_sync
#define del_timer_sync(t)	timer_delete_sync(t)
#endif

/* All DRM ioctls are unlocked by default; DRM_UNLOCKED flag was removed. */
#ifndef DRM_UNLOCKED
#define DRM_UNLOCKED		0
#endif

/* iommu_present() was removed; SM4450 uses apps_smmu (ARM SMMU v2). */
#ifndef iommu_present
#define iommu_present(bus)	(true)
#endif

/*
 * Linux 7.3 renamed struct drm_atomic_state and its lifecycle helpers to
 * struct drm_atomic_commit / drm_atomic_commit_*.
 */
#define drm_atomic_state		drm_atomic_commit
#define drm_atomic_state_alloc		drm_atomic_commit_alloc
#define drm_atomic_state_clear		drm_atomic_commit_clear
#define drm_atomic_state_default_clear	drm_atomic_commit_default_clear
#define drm_atomic_state_default_release drm_atomic_commit_default_release
#define drm_atomic_state_get		drm_atomic_commit_get
#define drm_atomic_state_init		drm_atomic_commit_init
#define drm_atomic_state_put		drm_atomic_commit_put

/*
 * Downstream QCOM helpers absent from mainline Linux 7.3.5 headers.
 * Defined here because Kbuild places kernel/include before KCFLAGS -I paths,
 * which shadows #include_next wrappers for existing kernel headers.
 */
static inline int qcom_scm_mem_protect_sd_ctrl(u32 devid, phys_addr_t mem_addr,
					       u64 mem_size, u32 vmid)
{
	return -EOPNOTSUPP;
}

static inline int rpmh_mode_solver_set(const struct device *dev, bool enable)
{
	return 0;
}

static inline int rpmh_write_sleep_and_wake(const struct device *dev)
{
	return 0;
}

#endif /* __KERNEL__ && !__ASSEMBLY__ */

#endif /* _DISPLAY_COMPAT_H */
