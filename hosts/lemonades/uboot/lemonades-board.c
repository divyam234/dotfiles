// SPDX-License-Identifier: GPL-2.0-only
#include <asm/global_data.h>
#include <asm/io.h>
#include <asm/system.h>
#include <dm/ofnode.h>
#include <fdt_support.h>
#include <log.h>

DECLARE_GLOBAL_DATA_PTR;

/* XBL arms the APSS watchdog before handing over. Neither ABL nor upstream
 * U-Boot stops it, and U-Boot's driver cannot reprogram it: it caps the bite
 * time at 0xfffff ticks, about 32 seconds at the 32.768 kHz sleep clock, so
 * the firmware's longer timeout survives and resets the board mid-session.
 * Disable it before anything else runs, or the whole boot dies on a timer.
 */
#define KONA_APSS_WDT_RST 0x4
#define KONA_APSS_WDT_EN 0x8

/* Called from board_late_init(), after driver model and libfdt are ready. */
void qcom_late_init(void)
{
	ofnode node = ofnode_by_compatible(ofnode_null(), "qcom,kpss-wdt");
	fdt_addr_t base;
	void __iomem *wdt;
	u32 enable;

	if (!ofnode_valid(node))
		return;
	base = ofnode_get_addr(node);
	if (base == FDT_ADDR_T_NONE)
		return;

	wdt = (void __iomem *)base;
	enable = readl(wdt + KONA_APSS_WDT_EN);
	writel(0, wdt + KONA_APSS_WDT_EN);
	writel(1, wdt + KONA_APSS_WDT_RST);
	log_info("APSS watchdog %s (was %#x)\n",
		 readl(wdt + KONA_APSS_WDT_EN) ? "still enabled" : "disabled",
		 enable);
	log_info("EL %u reloc %#lx ram_top %#lx\n", current_el(),
		 (ulong)gd->relocaddr, (ulong)gd->ram_top);
}
