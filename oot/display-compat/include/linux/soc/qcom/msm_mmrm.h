/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef _DISPLAY_COMPAT_MSM_MMRM_H
#define _DISPLAY_COMPAT_MSM_MMRM_H

#include <linux/bits.h>
#include <linux/types.h>

struct clk;

enum mmrm_client_type {
	MMRM_CLIENT_CLOCK = 0,
};

enum mmrm_client_domain {
	MMRM_CLIENT_DOMAIN_DISPLAY = 0,
};

enum mmrm_client_priority {
	MMRM_CLIENT_PRIOR_LOW = 0,
	MMRM_CLIENT_PRIOR_HIGH,
};

enum mmrm_client_cb_type {
	MMRM_CLIENT_RESOURCE_VALUE_CHANGE = 0,
};

#define MMRM_CLIENT_DATA_FLAG_RESERVE_ONLY	BIT(0)

struct mmrm_client_notifier_data {
	enum mmrm_client_cb_type cb_type;
	union {
		struct {
			unsigned long new_val;
		} val_chng;
	} cb_data;
	void *pvt_data;
};

struct mmrm_client_desc {
	enum mmrm_client_type client_type;
	struct {
		struct {
			enum mmrm_client_domain client_domain;
			u32 client_id;
			char name[32];
			struct clk *clk;
		} desc;
	} client_info;
	enum mmrm_client_priority priority;
	void *pvt_data;
	int (*notifier_callback_fn)(struct mmrm_client_notifier_data *data);
};

struct mmrm_client_data {
	u32 num_hw_blocks;
	u32 flags;
};

#endif
