#include "BIOS_Handoff.h"

/* Stage 2: load the boot manager from the sectors after this loader. */
void bios_loader_main(BIOS_BOOT_PARAMS *params)
{
    if (!params || params->signature != BIOS_BOOT_PARAMS_SIGNATURE) {
        bios_fail("bad boot parameters");
    }

    bios_read_sectors_fn read_sectors = (bios_read_sectors_fn)params->read_sectors_ptr;
    uint8_t *image = (uint8_t *)BIOS_BOOTMANAGER_ADDRESS;
    const BIOS_BOOTMANAGER_HEADER *header = (const BIOS_BOOTMANAGER_HEADER *)image;

    if (read_sectors(params->boot_drive, BIOS_BOOTMANAGER_LBA, 0, 1, image) != 0) {
        bios_fail("cannot read the boot manager");
    }
    if (header->magic != BIOS_BOOTMANAGER_MAGIC || header->image_size == 0u ||
        header->image_size > BIOS_BOOTMANAGER_MAX_SIZE) {
        bios_fail("no boot manager on this disk");
    }

    const uint32_t total = (header->image_size + 511u) / 512u;
    for (uint32_t done = 1; done < total;) {
        uint32_t count = total - done;
        if (count > BIOS_READ_MAX_SECTORS) count = BIOS_READ_MAX_SECTORS;
        if (read_sectors(params->boot_drive, BIOS_BOOTMANAGER_LBA + done, 0, count,
                         image + done * 512u) != 0) {
            bios_fail("cannot read the boot manager");
        }
        done += count;
    }

    ((void (*)(BIOS_BOOT_PARAMS *))BIOS_BOOTMANAGER_ADDRESS)(params);
    bios_fail("the boot manager returned");
}
