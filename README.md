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
- `build_target`: `bringup` (`Image` + `sm4450-qrd.dtb` + ported `parrot`/`ravelin` drivers) | `image_only`
