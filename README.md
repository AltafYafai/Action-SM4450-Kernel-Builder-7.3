# Action-SM4450-Kernel-Builder-7.3

Public GitHub Actions builder for **Xiaomi SM4450 (`sky` / `parrot`)** targeting **`android18-7.3-lts` (`7.3.5`)**.

Uses public runner minutes while pulling from the private kernel repo [`AltafYafai/android_kernel_xiaomi_sm4450_7.3`](https://github.com/AltafYafai/android_kernel_xiaomi_sm4450_7.3).

## Setup
Add a read-only GitHub token secret named **`KERNEL_REPO_TOKEN`** in:
**Settings → Secrets and variables → Actions → New repository secret**
(Fine-grained PAT scoped to `AltafYafai/android_kernel_xiaomi_sm4450_7.3` with `Contents: Read-only`).

## Usage
Open **Actions → Build SM4450 Kernel (android18-7.3) → Run workflow**:
- `kernel_branch`: `bringup/android18-7.3`
- `lto_mode`: `none` (fast bring-up) | `thin` | `full`
- `build_target`:
  - `drivers_only` — fast compile check for ported drivers
  - `bringup` — `Image` + `sm4450-qrd.dtb` + all 4 ported `sky` DTBs/DTBOs
  - `image_only` — `Image` + `sm4450-qrd.dtb`
  - `bootimg` — Gate 2: builds in-tree modules and packages `boot.img`, `vendor_boot.img` (base ramdisk + 7.3.5 dtb/modules), and `dtbo.img`
    - uses `stock_boot_url` / `stock_vendor_boot_url` (defaults: `test-aosp-repack-19` release assets) as the header/ramdisk source

Gate 2 output (`dist/` for `bootimg`): `Image`, `boot.img`, `vendor_boot.img`, `dtbo.img`, `dtbs/`.
