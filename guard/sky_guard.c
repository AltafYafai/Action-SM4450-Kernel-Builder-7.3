// SPDX-License-Identifier: GPL-2.0-only
/*
 * Test builds only. If a test kernel crashes, hangs or never gets to a
 * usable android, the phone ends up in fastboot by itself.
 *
 * - the restart reason is set to "bootloader" while the kernel runs
 * - the apps watchdog resets the phone when timers or workqueues stop
 * - no systemui, recovery or fastbootd after "deadline" seconds is a panic
 */

#include <linux/fs.h>
#include <linux/io.h>
#include <linux/jiffies.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/panic.h>
#include <linux/reboot.h>
#include <linux/regmap.h>
#include <linux/sched/signal.h>
#include <linux/spmi.h>
#include <linux/suspend.h>
#include <linux/timer.h>
#include <linux/workqueue.h>
#include "sky_log.h"

#define WDT_RST		0x04
#define WDT_EN		0x08
#define WDT_BARK	0x10
#define WDT_BITE	0x14
#define WDT_HZ		32765
#define WDT_SECS	30

#define SDAM_REASON	0x7148
#define REASON_NONE	0
#define REASON_FASTBOOT	2

static unsigned int deadline = 180;
module_param(deadline, uint, 0444);

static void __iomem *wdt;
static struct timer_list pet_timer;
static struct delayed_work guard_work;
static unsigned long last_work;
static bool reason_set, android_up;

static int set_reason(unsigned int val)
{
	struct device_node *np;
	int ret = -ENODEV;
	u32 reg;

	for_each_compatible_node(np, NULL, "qcom,spmi-sdam") {
		struct spmi_device *sdev;
		struct regmap *map;

		if (of_property_read_u32(np, "reg", &reg) || reg != 0x7100)
			continue;
		sdev = spmi_find_device_by_of_node(np->parent);
		map = sdev ? dev_get_regmap(&sdev->dev, NULL) : NULL;
		if (map)
			ret = regmap_update_bits(map, SDAM_REASON, 0xfe, val << 1);
		of_node_put(np);
		break;
	}
	return ret;
}

static void wdt_start(void)
{
	writel(0, wdt + WDT_EN);
	writel(1, wdt + WDT_RST);
	writel(WDT_SECS * WDT_HZ, wdt + WDT_BARK);
	writel(WDT_SECS * WDT_HZ, wdt + WDT_BITE);
	writel(1, wdt + WDT_EN);
}

static void pet(struct timer_list *t)
{
	if (time_after(jiffies, last_work + 60 * HZ))
		panic("sky_guard: workqueues are stuck");
	writel(1, wdt + WDT_RST);
	mod_timer(&pet_timer, jiffies + 5 * HZ);
}

static bool usable(void)
{
	static const char * const names[] = { "ndroid.systemui", "recovery", "fastbootd" };
	struct task_struct *p;
	bool found = false;
	int i;

	rcu_read_lock();
	for_each_process(p) {
		for (i = 0; i < ARRAY_SIZE(names); i++)
			found |= !strcmp(p->comm, names[i]);
		if (found)
			break;
	}
	rcu_read_unlock();
	return found;
}

static void guard_fn(struct work_struct *work)
{
	last_work = jiffies;
	if (!reason_set && !set_reason(REASON_FASTBOOT)) {
		reason_set = true;
		pr_info("sky_guard: armed, a crash goes to fastboot\n");
	}
	if (!android_up && usable()) {
		android_up = true;
		pr_info("sky_guard: userspace is up after %lld s\n", ktime_get_boottime_seconds());
	}
	if (!android_up && ktime_get_boottime_seconds() > deadline)
		panic("sky_guard: userspace is not up after %u s", deadline);
	schedule_delayed_work(&guard_work, 2 * HZ);
}

static int guard_reboot(struct notifier_block *nb, unsigned long ev, void *cmd)
{
	/* a named target is handled by qcom-reboot-reason */
	if (cmd && *(char *)cmd)
		return NOTIFY_DONE;
	if (ev == SYS_POWER_OFF || ev == SYS_HALT || android_up)
		set_reason(REASON_NONE);
	return NOTIFY_DONE;
}
static struct notifier_block reboot_nb = { .notifier_call = guard_reboot, .priority = 100 };

static int guard_pm(struct notifier_block *nb, unsigned long ev, void *unused)
{
	if (ev == PM_SUSPEND_PREPARE) {
		timer_delete_sync(&pet_timer);
		writel(0, wdt + WDT_EN);
	} else if (ev == PM_POST_SUSPEND) {
		last_work = jiffies;
		wdt_start();
		mod_timer(&pet_timer, jiffies + 5 * HZ);
	}
	return NOTIFY_DONE;
}
static struct notifier_block pm_nb = { .notifier_call = guard_pm };

static int __init sky_guard_init(void)
{
	wdt = ioremap(0x17410000, 0x1000);
	if (!wdt)
		return -ENOMEM;

	/* the built-in cmdline says panic=0, which hangs forever */
	panic_timeout = 5;
	last_work = jiffies;
	wdt_start();
	timer_setup(&pet_timer, pet, 0);
	mod_timer(&pet_timer, jiffies + 5 * HZ);
	INIT_DELAYED_WORK(&guard_work, guard_fn);
	schedule_delayed_work(&guard_work, 0);
	register_reboot_notifier(&reboot_nb);
	register_pm_notifier(&pm_nb);
	kthread_run(k73_thread, NULL, "sky_log");
	return 0;
}
module_init(sky_guard_init);

MODULE_DESCRIPTION("Return to fastboot when a test kernel fails");
MODULE_LICENSE("GPL");
