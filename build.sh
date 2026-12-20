#!/usr/bin/env bash
set -euo pipefail

# Public builder for Xiaomi SM4450 (sky / parrot) android18-7.3-lts bring-up.
# Supports cloning private AltafYafai/android_kernel_xiaomi_sm4450_7.3 via KERNEL_REPO_TOKEN.

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT_DIR="${OUT_DIR:-${WORKDIR}/out}"
DIST_DIR="${DIST_DIR:-$(pwd)/dist}"
TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-${WORKDIR}/toolchain}"

KERNEL_REPO_SLUG="${KERNEL_REPO_SLUG:-AltafYafai/android_kernel_xiaomi_sm4450_7.3}"
KERNEL_BRANCH="${KERNEL_BRANCH:-bringup/android18-7.3}"
LTO_MODE="${LTO_MODE:-none}"            # none | thin | full
BUILD_TARGET="${BUILD_TARGET:-bringup}" # bringup | image_only
CLANG_TAG="${CLANG_TAG:-clang-r596125}"
CLANG_REF="${CLANG_REF:-refs/tags/android-17.0.0_r2}"

log() { echo -e "\n\033[1;36m[SM4450-7.3]\033[0m $*"; }

mkdir -p "${WORKDIR}" "${OUT_DIR}" "${DIST_DIR}"

# 1. Toolchain
if [ ! -x "${TOOLCHAIN_DIR}/bin/clang" ]; then
  log "Downloading AOSP ${CLANG_TAG} (${CLANG_REF})..."
  mkdir -p "${TOOLCHAIN_DIR}"
  curl -fsSL "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/${CLANG_REF}/${CLANG_TAG}.tar.gz" -o "${WORKDIR}/clang.tar.gz"
  tar -xzf "${WORKDIR}/clang.tar.gz" -C "${TOOLCHAIN_DIR}"
  rm -f "${WORKDIR}/clang.tar.gz"
fi
export PATH="${TOOLCHAIN_DIR}/bin:${PATH}"
log "Using Clang: $(clang --version | head -n 1)"

# 2. Clone kernel (uses KERNEL_REPO_TOKEN when repo is private)
if [ ! -d "${WORKDIR}/kernel/.git" ]; then
  log "Cloning ${KERNEL_REPO_SLUG} (${KERNEL_BRANCH})..."
  if [ -n "${KERNEL_REPO_TOKEN:-}" ]; then
    git clone --depth=1 --single-branch -b "${KERNEL_BRANCH}" \
      "https://x-access-token:${KERNEL_REPO_TOKEN}@github.com/${KERNEL_REPO_SLUG}.git" \
      "${WORKDIR}/kernel"
  else
    git clone --depth=1 --single-branch -b "${KERNEL_BRANCH}" \
      "https://github.com/${KERNEL_REPO_SLUG}.git" \
      "${WORKDIR}/kernel"
  fi
fi

# 3. Configure
cd "${WORKDIR}/kernel"
MAKE_ARGS=(
  "ARCH=arm64"
  "LLVM=1"
  "LLVM_IAS=1"
  "O=${OUT_DIR}"
  "CC=ccache clang"
)

log "Generating gki_defconfig..."
make "${MAKE_ARGS[@]}" gki_defconfig

if [ -f "arch/arm64/configs/vendor/sm4450_73_bringup.config" ]; then
  log "Merging sm4450_73_bringup.config..."
  ./scripts/kconfig/merge_config.sh -m -O "${OUT_DIR}" "${OUT_DIR}/.config" arch/arm64/configs/vendor/sm4450_73_bringup.config
fi

case "${LTO_MODE}" in
  full)
    ./scripts/config --file "${OUT_DIR}/.config" --enable LTO_CLANG_FULL --disable LTO_CLANG_THIN --disable LTO_NONE
    ;;
  thin)
    ./scripts/config --file "${OUT_DIR}/.config" --disable LTO_CLANG_FULL --enable LTO_CLANG_THIN --disable LTO_NONE
    ;;
  none)
    ./scripts/config --file "${OUT_DIR}/.config" --disable LTO_CLANG_FULL --disable LTO_CLANG_THIN --enable LTO_NONE
    ;;
esac

./scripts/config --file "${OUT_DIR}/.config" \
  --disable DEBUG_INFO \
  --disable DEBUG_INFO_DWARF5 \
  --disable DEBUG_INFO_BTF \
  --enable DEBUG_INFO_NONE

make "${MAKE_ARGS[@]}" olddefconfig

log "Resolved SM4450 bring-up config symbols:"
grep -E "CONFIG_(ARCH_PARROT|ARCH_RAVELIN|PINCTRL_PARROT|PINCTRL_RAVELIN|INTERCONNECT_QCOM_PARROT|INTERCONNECT_QCOM_RAVELIN|SM_VIDEOCC_PARROT|SM_GCC_4450|QCOM_RPMH|QCOM_COMMAND_DB)=" "${OUT_DIR}/.config" || true

# 4. Build
TARGETS=("Image" "qcom/sm4450-qrd.dtb")
if [ "${BUILD_TARGET}" = "bringup" ]; then
  TARGETS+=(
    "drivers/pinctrl/qcom/pinctrl-parrot.o"
    "drivers/pinctrl/qcom/pinctrl-ravelin.o"
    "drivers/interconnect/qcom/parrot.o"
    "drivers/interconnect/qcom/ravelin.o"
    "drivers/clk/qcom/videocc-parrot.o"
  )
fi

log "Building targets: ${TARGETS[*]}"
make "${MAKE_ARGS[@]}" -j"$(nproc)" "${TARGETS[@]}"

# 5. Collect outputs
cp -f "${OUT_DIR}/arch/arm64/boot/Image" "${DIST_DIR}/"
cp -f "${OUT_DIR}/arch/arm64/boot/dts/qcom/sm4450-qrd.dtb" "${DIST_DIR}/"
ls -lh "${DIST_DIR}/"
strings "${DIST_DIR}/Image" | grep -m 1 "^Linux version "
