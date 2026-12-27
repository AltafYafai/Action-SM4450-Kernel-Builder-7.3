/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_SECURE_BUFFER_H
#define _DISPLAY_COMPAT_SECURE_BUFFER_H

#include_next <soc/qcom/secure_buffer.h>

#ifndef VMID_CP_SEC_DISPLAY
#define VMID_CP_SEC_DISPLAY		QCOM_SCM_VMID_CP_SEC_DISPLAY
#endif
#ifndef VMID_CP_CAMERA_PREVIEW
#define VMID_CP_CAMERA_PREVIEW		QCOM_SCM_VMID_CP_CAMERA_PREVIEW
#endif
#ifndef VMID_TVM
#define VMID_TVM			QCOM_SCM_VMID_TVM
#endif

#endif
