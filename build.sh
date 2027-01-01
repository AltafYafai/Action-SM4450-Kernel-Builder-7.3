#!/usr/bin/env bash
set -euo pipefail

# Fast public builder for Xiaomi SM4450 (sky / parrot) android18-7.3-lts bring-up.
# Supports cloning private AltafYafai/android_kernel_xiaomi_sm4450_7.3 via KERNEL_REPO_TOKEN.

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT_DIR="${OUT_DIR:-${WORKDIR}/out}"
DIST_DIR="${DIST_DIR:-$(pwd)/dist}"
TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-${WORKDIR}/toolchain}"
BUILDER_DIR="${BUILDER_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"

KERNEL_REPO_SLUG="${KERNEL_REPO_SLUG:-AltafYafai/android_kernel_xiaomi_sm4450_7.3}"
KERNEL_BRANCH="${KERNEL_BRANCH:-sky-qpr2-dev}"
DTS_REPO_SLUG="${DTS_REPO_SLUG:-AltafYafai/android_kernel_xiaomi_sm4450-devicetrees_7.3}"
DTS_BRANCH="${DTS_BRANCH:-bringup/android18-7.3}"
MODULES_REPO_SLUG="${MODULES_REPO_SLUG:-AltafYafai/android_kernel_xiaomi_sm4450-modules_7.3}"
MODULES_BRANCH="${MODULES_BRANCH:-sky-qpr2-dev}"
[ "${BUILD_TARGET:-}" = "audio_check" ] && MODULES_BRANCH="sky-qpr2-audio"
STACKS="${STACKS:-audio video data camera}"  # vendor driver sets to add: audio video data camera
LTO_MODE="${LTO_MODE:-none}"            # none | thin | full
BUILD_TARGET="${BUILD_TARGET:-bringup}" # drivers_only | bringup | image_only | bootimg | oot_kgsl | oot_display | phase61
CLANG_TAG="${CLANG_TAG:-clang-r596125}"
CLANG_REF="${CLANG_REF:-refs/tags/android-17.0.0_r2}"
EXTRA_TARGETS="${EXTRA_TARGETS:-}"
STOCK_BOOT_URL="${STOCK_BOOT_URL:-}"
STOCK_VENDOR_BOOT_URL="${STOCK_VENDOR_BOOT_URL:-}"
STOCK_BOOT_IMG="${STOCK_BOOT_IMG:-}"
STOCK_VENDOR_BOOT_IMG="${STOCK_VENDOR_BOOT_IMG:-}"

# Deterministic timestamps & maximum ccache hit rate
# settings shows "unavailable" when this is not a real date
export KBUILD_BUILD_TIMESTAMP="$(LC_ALL=C TZ=UTC date)"
export KBUILD_BUILD_USER="ci"
export KBUILD_BUILD_HOST="gha"
export CCACHE_BASEDIR="${WORKDIR}"
export CCACHE_NOHASHDIR=1
export CCACHE_SLOPPINESS="time_macros,file_macro,include_file_mtime,include_file_ctime"
export CCACHE_MAXSIZE="${CCACHE_MAXSIZE:-4G}"
export CCACHE_COMPRESS=1
export CCACHE_COMPRESSLEVEL=1

log() { echo -e "\n\033[1;36m[SM4450-7.3]\033[0m $*"; }

mkdir -p "${WORKDIR}" "${OUT_DIR}" "${DIST_DIR}"

# 1. Toolchain
if [ ! -x "${TOOLCHAIN_DIR}/bin/clang" ]; then
  log "Downloading AOSP ${CLANG_TAG} (${CLANG_REF})..."
  mkdir -p "${TOOLCHAIN_DIR}"
  curl -fsSL "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/${CLANG_REF}/${CLANG_TAG}.tar.gz" -o "${WORKDIR}/clang.tar.gz"
  tar -I "gzip -d" -xf "${WORKDIR}/clang.tar.gz" -C "${TOOLCHAIN_DIR}"
  rm -f "${WORKDIR}/clang.tar.gz"
fi
export PATH="${TOOLCHAIN_DIR}/bin:${PATH}"
log "Using Clang: $(clang --version | head -n 1)"

clone_repo() {
  local slug="$1" branch="$2" dest="$3"
  if [ -n "${KERNEL_REPO_TOKEN:-}" ]; then
    git clone --depth=1 --single-branch -b "${branch}" \
      "https://x-access-token:${KERNEL_REPO_TOKEN}@github.com/${slug}.git" "${dest}"
  else
    git clone --depth=1 --single-branch -b "${branch}" \
      "https://github.com/${slug}.git" "${dest}"
  fi
}

# 2. Clone kernel (uses KERNEL_REPO_TOKEN when repo is private)
if [ ! -d "${WORKDIR}/kernel/.git" ]; then
  log "Cloning ${KERNEL_REPO_SLUG} (${KERNEL_BRANCH})..."
  clone_repo "${KERNEL_REPO_SLUG}" "${KERNEL_BRANCH}" "${WORKDIR}/kernel"
fi

# 2b. Clone devicetrees for sky DTB/DTBO compilation
if [ ! -d "${WORKDIR}/devicetrees/.git" ]; then
  log "Cloning ${DTS_REPO_SLUG} (${DTS_BRANCH})..."
  clone_repo "${DTS_REPO_SLUG}" "${DTS_BRANCH}" "${WORKDIR}/devicetrees"
fi

# 3. Configure
cd "${WORKDIR}/kernel"
JOBS="$(( $(nproc) + 1 ))"
MAKE_ARGS=(
  "ARCH=arm64"
  "LLVM=1"
  "LLVM_IAS=1"
  "O=${OUT_DIR}"
  "CC=ccache clang"
)

log "Generating gki_defconfig (jobs=${JOBS})..."
make "${MAKE_ARGS[@]}" -j"${JOBS}" gki_defconfig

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

# Speed up bring-up compiles: drop debug info, BTF, and heavy sanitizers
./scripts/config --file "${OUT_DIR}/.config" \
  --disable DEBUG_INFO \
  --disable DEBUG_INFO_DWARF5 \
  --disable DEBUG_INFO_DWARF4 \
  --disable DEBUG_INFO_BTF \
  --disable DEBUG_INFO_BTF_MODULES \
  --enable DEBUG_INFO_NONE \
  --disable KASAN \
  --disable KASAN_HW_TAGS \
  --disable KCSAN \
  --disable UBSAN \
  --disable WERROR

# wifi firmware goes into the kernel, so it is there before vendor is mounted
FW_DIR="${BUILDER_DIR}/config/firmware"
FW_LIST="$(cd "${FW_DIR}" && find ath10k -name '*.bin' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ *$//')"
./scripts/config --file "${OUT_DIR}/.config" --set-str EXTRA_FIRMWARE "${FW_LIST}" --set-str EXTRA_FIRMWARE_DIR "${FW_DIR}"

make "${MAKE_ARGS[@]}" -j"${JOBS}" olddefconfig

log "Resolved SM4450 bring-up config symbols:"
grep -E "CONFIG_(ARCH_PARROT|ARCH_RAVELIN|PINCTRL_PARROT|PINCTRL_RAVELIN|INTERCONNECT_QCOM_PARROT|INTERCONNECT_QCOM_RAVELIN|SM_VIDEOCC_PARROT|SM_GCC_4450|QCOM_RPMH|QCOM_COMMAND_DB|QCOM_MDT_LOADER|QCOM_TZMEM|REGULATOR_QCOM_GDSC|ARM_SMMU|ARM_SMMU_QCOM|ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT|PSTORE_RAM|VT|VT_CONSOLE|FB|FB_CORE|DRM_SIMPLEDRM|DRM_FBDEV_EMULATION|FRAMEBUFFER_CONSOLE|USB_DWC3_QCOM|PHY_QCOM_USB_SNPS_FEMTO_V2|ANDROID_BINDER_IPC|ANDROID_BINDER_IPC_RUST|ANDROID_BINDERFS|ANDROID_BINDER_DEVICES|RUST|ANDROID_BPF_FD_LOADER|DEBUG_INFO_BTF|CMDLINE)=" "${OUT_DIR}/.config" || true
grep -E "^# CONFIG_ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT is not set$" "${OUT_DIR}/.config" || true

if ! grep -qE "^CONFIG_ANDROID_BINDER_IPC(_RUST)?=y$" "${OUT_DIR}/.config"; then
  log "ERROR: Neither CONFIG_ANDROID_BINDER_IPC nor CONFIG_ANDROID_BINDER_IPC_RUST is enabled!"
  exit 1
fi

# 4. Build
PORTED_DRIVERS=(
  "drivers/pinctrl/qcom/pinctrl-parrot.o"
  "drivers/pinctrl/qcom/pinctrl-ravelin.o"
  "drivers/interconnect/qcom/parrot.o"
  "drivers/interconnect/qcom/ravelin.o"
  "drivers/clk/qcom/videocc-parrot.o"
)

build_oot_kgsl() {
  if [ ! -d "${WORKDIR}/modules/.git" ]; then
    log "Cloning ${MODULES_REPO_SLUG} (${MODULES_BRANCH})..."
    clone_repo "${MODULES_REPO_SLUG}" "${MODULES_BRANCH}" "${WORKDIR}/modules"
  fi
  local KGSL_DIR="${WORKDIR}/modules/qcom/opensource/graphics-kernel"
  local KGSL_COMPAT_INC="${BUILDER_DIR}/oot/kgsl-compat/include"
  if [ -d "${WORKDIR}/modules/compat-7.3/kgsl-compat/include" ]; then
    KGSL_COMPAT_INC="${WORKDIR}/modules/compat-7.3/kgsl-compat/include"
    log "Using integrated compat-7.3 KGSL headers and patches from ${MODULES_REPO_SLUG}"
  elif [ -d "${BUILDER_DIR}/oot/kgsl-compat/patches" ]; then
    for p in "${BUILDER_DIR}/oot/kgsl-compat/patches"/*.patch; do
      [ -f "${p}" ] || continue
      if git -C "${WORKDIR}/modules" apply --reverse --check "${p}" >/dev/null 2>&1; then
        log "Patch already applied: $(basename "${p}")"
      else
        log "Applying patch: $(basename "${p}")"
        git -C "${WORKDIR}/modules" apply "${p}"
      fi
    done
  fi
  log "Resolved KGSL-relevant config symbols:"
  grep -E "CONFIG_(ARM_SMMU|ARM_SMMU_QCOM|IOMMU_IO_PGTABLE_LPAE|SHMEM|SYNC_FILE|PM_DEVFREQ|QCOM_LLCC|QCOM_SMCINVOKE|QCOM_SECURE_BUFFER|QCOM_VA_MINIDUMP|DEVFREQ_GOV_QCOM_ADRENO_TZ|DEVFREQ_GOV_QCOM_GPUBW_MON|QCOM_KGSL)=" "${OUT_DIR}/.config" || true
  log "Checking graphics-kernel (msm_kgsl.ko) compile against 7.3.5 (-k)..."
  set +e
  make "${MAKE_ARGS[@]}" -j"${JOBS}" -k \
    M="${KGSL_DIR}" \
    KGSL_PATH="${KGSL_DIR}" \
    KERNEL_SRC="${WORKDIR}/kernel" \
    KCFLAGS="-I${KGSL_COMPAT_INC} -I${WORKDIR}/kernel/drivers/misc/qcom_smcinvoke" \
    CONFIG_QCOM_KGSL=m \
    ${EXTRA_TARGETS} \
    modules 2>&1 | tee "${DIST_DIR}/oot_kgsl_build.log"
  local KGSL_RC="${PIPESTATUS[0]}"
  set -e
  grep -E "error:|fatal error:|ERROR: modpost|undefined!" "${DIST_DIR}/oot_kgsl_build.log" | sort -u > "${DIST_DIR}/oot_kgsl_errors.txt" || true
  log "KGSL distinct error lines: $(wc -l < "${DIST_DIR}/oot_kgsl_errors.txt")"
  head -n 200 "${DIST_DIR}/oot_kgsl_errors.txt" || true
  if [ -f "${KGSL_DIR}/msm_kgsl.ko" ]; then
    cp -f "${KGSL_DIR}/msm_kgsl.ko" "${DIST_DIR}/"
    log "BUILT msm_kgsl.ko: $(ls -lh "${DIST_DIR}/msm_kgsl.ko")"
  fi
  return "${KGSL_RC}"
}

build_oot_display() {
  if [ ! -d "${WORKDIR}/modules/.git" ]; then
    log "Cloning ${MODULES_REPO_SLUG} (${MODULES_BRANCH})..."
    clone_repo "${MODULES_REPO_SLUG}" "${MODULES_BRANCH}" "${WORKDIR}/modules"
  fi
  local DISP_ROOT="${WORKDIR}/modules/qcom/opensource/display-drivers"
  local SYNC_FENCE_DIR="${WORKDIR}/modules/qcom/opensource/mm-drivers/sync_fence"
  local XIAOMI_MISC_DIR="${WORKDIR}/modules/xiaomi/misc"
  local XIAOMI_TOUCH_DIR="${WORKDIR}/modules/xiaomi/touch"
  local DISP_COMPAT_INC="${BUILDER_DIR}/oot/display-compat/include"
  local KGSL_COMPAT_INC="${BUILDER_DIR}/oot/kgsl-compat/include"
  if [ -d "${WORKDIR}/modules/compat-7.3/display-compat/include" ]; then
    DISP_COMPAT_INC="${WORKDIR}/modules/compat-7.3/display-compat/include"
    KGSL_COMPAT_INC="${WORKDIR}/modules/compat-7.3/kgsl-compat/include"
    log "Using integrated compat-7.3 display headers and patches from ${MODULES_REPO_SLUG}"
  elif [ -d "${BUILDER_DIR}/oot/display-compat/patches" ]; then
    for p in "${BUILDER_DIR}/oot/display-compat/patches"/*.patch; do
      [ -f "${p}" ] || continue
      if git -C "${WORKDIR}/modules" apply --reverse --check "${p}" >/dev/null 2>&1; then
        log "Patch already applied: $(basename "${p}")"
      else
        log "Applying patch: $(basename "${p}")"
        git -C "${WORKDIR}/modules" apply "${p}"
      fi
    done
  fi
  set +e
  : > "${DIST_DIR}/oot_display_build.log"
  log "=== Building xiaomi/misc modules ===" | tee -a "${DIST_DIR}/oot_display_build.log"
  make "${MAKE_ARGS[@]}" -j"${JOBS}" -k \
    M="${XIAOMI_MISC_DIR}" \
    KERNEL_SRC="${WORKDIR}/kernel" \
    KCFLAGS="-I${WORKDIR}/modules/xiaomi/include -Wno-error" \
    modules 2>&1 | tee -a "${DIST_DIR}/oot_display_build.log"
  local XM_RC="${PIPESTATUS[0]}"

  local TOUCH_SYMS=""
  [ -f "${XIAOMI_MISC_DIR}/Module.symvers" ] && TOUCH_SYMS="${XIAOMI_MISC_DIR}/Module.symvers"
  log "=== Building xiaomi/touch modules (M19 sky: xiaomi_touch, nvt_36672c, fts_8720) ===" | tee -a "${DIST_DIR}/oot_display_build.log"
  make "${MAKE_ARGS[@]}" -j"${JOBS}" -k \
    M="${XIAOMI_TOUCH_DIR}" \
    KERNEL_SRC="${WORKDIR}/kernel" \
    KBUILD_EXTRA_SYMBOLS="${TOUCH_SYMS}" \
    KCFLAGS="-I${WORKDIR}/modules/xiaomi/include -Wno-error" \
    xiaomi_touch.ko nvt_36672c.ko fts_8720.ko 2>&1 | tee -a "${DIST_DIR}/oot_display_build.log"
  local XT_RC="${PIPESTATUS[0]}"

  log "=== Building mm-drivers/sync_fence (sync_fence.ko) ===" | tee -a "${DIST_DIR}/oot_display_build.log"
  make "${MAKE_ARGS[@]}" -j"${JOBS}" -k \
    M="${SYNC_FENCE_DIR}" \
    SYNC_FENCE_ROOT="${WORKDIR}/modules/qcom/opensource/mm-drivers/" \
    KERNEL_SRC="${WORKDIR}/kernel" \
    KCFLAGS="-I${WORKDIR}/modules/qcom/opensource/mm-drivers/sync_fence/include -Wno-error" \
    modules 2>&1 | tee -a "${DIST_DIR}/oot_display_build.log"
  local SF_RC="${PIPESTATUS[0]}"

  local EXTRA_SYMS=""
  [ -f "${SYNC_FENCE_DIR}/Module.symvers" ] && EXTRA_SYMS="${EXTRA_SYMS} ${SYNC_FENCE_DIR}/Module.symvers"
  [ -f "${XIAOMI_MISC_DIR}/Module.symvers" ] && EXTRA_SYMS="${EXTRA_SYMS} ${XIAOMI_MISC_DIR}/Module.symvers"
  EXTRA_SYMS="${EXTRA_SYMS# }"

  log "=== Building display-drivers/msm (msm_drm.ko, ravelin config) ===" | tee -a "${DIST_DIR}/oot_display_build.log"
  make "${MAKE_ARGS[@]}" -j"${JOBS}" -k \
    M="${DISP_ROOT}/msm" \
    DISPLAY_ROOT="${DISP_ROOT}" \
    KERNEL_SRC="${WORKDIR}/kernel" \
    CONFIG_ARCH_PARROT=n \
    CONFIG_ARCH_RAVELIN=y \
    CONFIG_DRM_MSM=m \
    CONFIG_DRM_SDE_VM=n \
    KBUILD_EXTRA_SYMBOLS="${EXTRA_SYMS}" \
    KCFLAGS="-include ${DISP_COMPAT_INC}/display_compat.h -I${DISP_COMPAT_INC} -I${KGSL_COMPAT_INC} -I${WORKDIR}/kernel/drivers/misc/qcom_smcinvoke -I${WORKDIR}/modules/xiaomi/include -Wno-error" \
    ${EXTRA_TARGETS} \
    modules 2>&1 | tee -a "${DIST_DIR}/oot_display_build.log"
  local DISP_RC="${PIPESTATUS[0]}"
  set -e
  grep -E "error:|fatal error:|ERROR: modpost|undefined!" "${DIST_DIR}/oot_display_build.log" | sort -u > "${DIST_DIR}/oot_display_errors.txt" || true
  log "Display distinct error lines: $(wc -l < "${DIST_DIR}/oot_display_errors.txt")"
  head -n 250 "${DIST_DIR}/oot_display_errors.txt" || true
  mkdir -p "${DIST_DIR}/oot_display"
  for ko in "${XIAOMI_MISC_DIR}"/*.ko "${XIAOMI_TOUCH_DIR}"/*.ko "${SYNC_FENCE_DIR}"/*.ko "${DISP_ROOT}/msm"/*.ko; do
    [ -f "${ko}" ] && cp -f "${ko}" "${DIST_DIR}/oot_display/"
  done
  ls -lh "${DIST_DIR}/oot_display/" || true
  if [ "${XM_RC}" -ne 0 ] || [ "${SF_RC}" -ne 0 ] || [ "${DISP_RC}" -ne 0 ]; then
    log "oot_display exit codes: xiaomi_misc=${XM_RC} xiaomi_touch=${XT_RC} sync_fence=${SF_RC} msm_drm=${DISP_RC}"
    return 1
  fi
  if [ "${XT_RC}" -ne 0 ]; then
    log "WARNING: xiaomi_touch exit code=${XT_RC} (continuing; check oot_display_build.log)"
  fi
  return 0
}

OOT_KGSL_RC=0
OOT_DISP_RC=0

case "${BUILD_TARGET}" in
  drivers_only)
    log "Fast check: preparing headers + building ported drivers & DTB only..."
    make "${MAKE_ARGS[@]}" -j"${JOBS}" modules_prepare qcom/sm4450-qrd.dtb "${PORTED_DRIVERS[@]}" ${EXTRA_TARGETS}
    cp -f "${OUT_DIR}/arch/arm64/boot/dts/qcom/sm4450-qrd.dtb" "${DIST_DIR}/"
    ;;
  audio_check)
    log "Compile check of the audio drivers only (no link, no symbols)..."
    make "${MAKE_ARGS[@]}" -j"${JOBS}" modules_prepare > /dev/null
    if [ "${EXTRA_TARGETS}" = "guard_only" ]; then
      cp "${BUILDER_DIR}/guard/symvers.txt" "${OUT_DIR}/Module.symvers"
      cp -a "${BUILDER_DIR}/guard" "${WORKDIR}/guard"
      make "${MAKE_ARGS[@]}" -C "${WORKDIR}/kernel" M="${WORKDIR}/guard" KBUILD_MODPOST_WARN=1 modules
      llvm-strip --strip-debug "${WORKDIR}/guard/sky_guard.ko"
      cp "${WORKDIR}/guard/sky_guard.ko" "${DIST_DIR}/"
      exit 0
    fi
    A="${WORKDIR}/modules/qcom/opensource/audio-kernel"
    [ -d "${A}" ] || clone_repo "${MODULES_REPO_SLUG}" "${MODULES_BRANCH}" "${WORKDIR}/modules"
    make "${MAKE_ARGS[@]}" -j"${JOBS}" -k -C "${WORKDIR}/kernel" M="${A}" AUDIO_ROOT="${A}" MODNAME=audio_dlkm \
      CONFIG_SND_SOC_AUTO=n KBUILD_MODPOST_WARN=1 modules > "${DIST_DIR}/audio.log" 2>&1 || true
    V="${WORKDIR}/modules/qcom/opensource/video-driver"
    make "${MAKE_ARGS[@]}" -j"${JOBS}" -k -C "${WORKDIR}/kernel" M="${V}" VIDEO_ROOT="${V}" CONFIG_ARCH_PARROT=n CONFIG_ARCH_RAVELIN=y \
      KBUILD_MODPOST_WARN=1 modules >> "${DIST_DIR}/audio.log" 2>&1 || true
    IPA_DIR="${WORKDIR}/modules/qcom/opensource/dataipa/drivers/platform/msm"
    make "${MAKE_ARGS[@]}" -j"${JOBS}" -k -C "${WORKDIR}/kernel" M="${IPA_DIR}" KBUILD_MODPOST_WARN=1 modules >> "${DIST_DIR}/audio.log" 2>&1 || true
    for d in datarmnet-ext/mem datarmnet/core; do
      make "${MAKE_ARGS[@]}" -j"${JOBS}" -k -C "${WORKDIR}/kernel" M="${WORKDIR}/modules/qcom/opensource/${d}" KBUILD_MODPOST_WARN=1 modules >> "${DIST_DIR}/audio.log" 2>&1 || true
    done
    CAM_DIR="${WORKDIR}/modules/qcom/opensource/camera-kernel"
    make "${MAKE_ARGS[@]}" -j"${JOBS}" -k -C "${WORKDIR}/kernel" M="${CAM_DIR}" CAMERA_KERNEL_ROOT="${CAM_DIR}" KERNEL_ROOT="${WORKDIR}/kernel" \
      MODNAME=camera KBUILD_MODPOST_WARN=1 modules >> "${DIST_DIR}/audio.log" 2>&1 || true
    grep -cE "error:" "${DIST_DIR}/audio.log" || true
    grep -hE "(error|fatal error):|\*\*\*" "${DIST_DIR}/audio.log" | sed "s#${WORKDIR}/##g" | sort | uniq -c | sort -rn | head -250 || true
    grep -cE '^ +CC \[M\]' "${DIST_DIR}/audio.log" || true
    grep -E '^ +LD \[M\]' "${DIST_DIR}/audio.log" || true
    ;;
  bringup)
    TARGETS=("Image" "qcom/sm4450-qrd.dtb" "${PORTED_DRIVERS[@]}")
    [ -n "${EXTRA_TARGETS}" ] && TARGETS+=(${EXTRA_TARGETS})
    log "Building targets: ${TARGETS[*]}"
    make "${MAKE_ARGS[@]}" -j"${JOBS}" "${TARGETS[@]}"
    cp -f "${OUT_DIR}/arch/arm64/boot/Image" "${DIST_DIR}/"
    cp -f "${OUT_DIR}/arch/arm64/boot/dts/qcom/sm4450-qrd.dtb" "${DIST_DIR}/"
    strings "${DIST_DIR}/Image" | grep -m 1 "^Linux version "
    ;;
  image_only)
    log "Building Image + qcom/sm4450-qrd.dtb..."
    make "${MAKE_ARGS[@]}" -j"${JOBS}" Image qcom/sm4450-qrd.dtb ${EXTRA_TARGETS}
    cp -f "${OUT_DIR}/arch/arm64/boot/Image" "${DIST_DIR}/"
    cp -f "${OUT_DIR}/arch/arm64/boot/dts/qcom/sm4450-qrd.dtb" "${DIST_DIR}/"
    strings "${DIST_DIR}/Image" | grep -m 1 "^Linux version "
    ;;
  bootimg)
    TARGETS=("Image" "qcom/sm4450-qrd.dtb" "${PORTED_DRIVERS[@]}")
    [ -n "${EXTRA_TARGETS}" ] && TARGETS+=(${EXTRA_TARGETS})
    log "Building targets: ${TARGETS[*]}"
    make "${MAKE_ARGS[@]}" -j"${JOBS}" "${TARGETS[@]}"
    cp -f "${OUT_DIR}/arch/arm64/boot/Image" "${DIST_DIR}/"
    cp -f "${OUT_DIR}/arch/arm64/boot/dts/qcom/sm4450-qrd.dtb" "${DIST_DIR}/"
    strings "${DIST_DIR}/Image" | grep -m 1 "^Linux version "
    log "Building in-tree modules (Gate 2 minimal set)..."
    make "${MAKE_ARGS[@]}" -j"${JOBS}" modules
    ;;
  oot_kgsl)
    log "Building kernel Image + modules for real Module.symvers before oot_kgsl..."
    make "${MAKE_ARGS[@]}" -j"${JOBS}" Image modules
    set +e
    build_oot_kgsl
    OOT_KGSL_RC=$?
    set -e
    log "ccache stats:"
    ccache -s || true
    exit "${OOT_KGSL_RC}"
    ;;
  oot_display)
    log "Building kernel Image + modules for real Module.symvers before oot_display..."
    make "${MAKE_ARGS[@]}" -j"${JOBS}" Image modules
    set +e
    build_oot_display
    OOT_DISP_RC=$?
    set -e
    log "ccache stats:"
    ccache -s || true
    exit "${OOT_DISP_RC}"
    ;;
  phase61)
    TARGETS=("Image" "qcom/sm4450-qrd.dtb" "${PORTED_DRIVERS[@]}")
    log "Building unified Phase 6.1 targets: ${TARGETS[*]} + modules"
    make "${MAKE_ARGS[@]}" -j"${JOBS}" "${TARGETS[@]}"
    cp -f "${OUT_DIR}/arch/arm64/boot/Image" "${DIST_DIR}/"
    cp -f "${OUT_DIR}/arch/arm64/boot/dts/qcom/sm4450-qrd.dtb" "${DIST_DIR}/"
    strings "${DIST_DIR}/Image" | grep -m 1 "^Linux version "
    make "${MAKE_ARGS[@]}" -j"${JOBS}" modules
    set +e
    build_oot_kgsl
    OOT_KGSL_RC=$?
    build_oot_display
    OOT_DISP_RC=$?
    set -e
    ;;
esac

log "Building sky DTBs/DTBOs against 7.3.5 headers..."
mkdir -p "${DIST_DIR}/dtbs"
DTC_FLAGS=(-Wno-unit_address_vs_reg -Wno-avoid_unnecessary_addr_size -Wno-alias_paths -Wno-unique_unit_address -Wno-interrupt_provider -Wno-graph_child_address)
for base in ravelin-sky-base.dts ravelin-sky-4gb-base.dts; do
  {
    cat "${WORKDIR}/devicetrees/qcom/${base}"
    if [ -f "${BUILDER_DIR}/config/sm4450-7.3-bringup.dtsi" ] && \
       ! grep -q "sm4450-7.3-bringup.dtsi" "${WORKDIR}/devicetrees/qcom/${base}"; then
      echo '#include "sm4450-7.3-bringup.dtsi"'
    fi
  } > "${WORKDIR}/out/${base}.src"
  cpp -nostdinc -I"${WORKDIR}/kernel/include" -I"${BUILDER_DIR}/config" -I"${WORKDIR}/devicetrees/qcom" -I"${WORKDIR}/devicetrees" \
    -I"${WORKDIR}/modules/qcom/opensource/audio-kernel/include" \
    -I"${WORKDIR}/modules/qcom/opensource/camera-kernel" -undef -x assembler-with-cpp \
    "${WORKDIR}/out/${base}.src" "${WORKDIR}/out/${base}.pre"
  dtc -@ -I dts -O dtb "${DTC_FLAGS[@]}" -o "${DIST_DIR}/dtbs/${base%.dts}.dtb" "${WORKDIR}/out/${base}.pre"
done
for ov in ravelin-sky-overlay.dtso ravelin-sky-4gb-overlay.dtso; do
  {
    cat "${WORKDIR}/devicetrees/qcom/${ov}"
    cat <<'DTBO_EOF'
#include <dt-bindings/clock/qcom,rpmh.h>
#include <dt-bindings/clock/qcom,sm4450-gcc.h>
#include <dt-bindings/clock/qcom,sm4450-gpucc.h>
#include <dt-bindings/interconnect/qcom,ravelin.h>
#include <dt-bindings/interrupt-controller/arm-gic.h>
#include <dt-bindings/regulator/qcom,rpmh-regulator-levels.h>
#include "ravelin-gpu.dtsi"
#include "ravelin-gpu-pwrlevels.dtsi"
#include "ravelin-sde.dtsi"
#include "ravelin-sde-display-sky-common.dtsi"
#include <dt-bindings/clock/qcom,sm4450-camcc.h>
#include <dt-bindings/msm-camera.h>
#include "camera/ravelin-camera-sensor-sky-common.dtsi"
DTBO_EOF
  } > "${WORKDIR}/out/${ov}.src"
  cpp -nostdinc -I"${WORKDIR}/kernel/include" -I"${WORKDIR}/devicetrees/qcom" \
    -I"${WORKDIR}/devicetrees/qcom/graphics/gpu" \
    -I"${WORKDIR}/devicetrees/qcom/display/display" \
    -I"${WORKDIR}/devicetrees" -I"${WORKDIR}/devicetrees/bindings" \
    -I"${WORKDIR}/modules/qcom/opensource/camera-kernel" \
    -undef -x assembler-with-cpp \
    "${WORKDIR}/out/${ov}.src" "${WORKDIR}/out/${ov}.pre"
  dtc -@ -I dts -O dtb "${DTC_FLAGS[@]}" -o "${DIST_DIR}/dtbs/${ov%.dtso}.dtbo" "${WORKDIR}/out/${ov}.pre"
done
ls -lh "${DIST_DIR}/dtbs/"

# 5. Gate 2 packaging: dtbo.img + boot.img + vendor_boot.img (minimal in-tree modules)
if [ "${BUILD_TARGET}" = "bootimg" ] || [ "${BUILD_TARGET}" = "phase61" ]; then
  TOOLS_DIR="${WORKDIR}/tools"
  mkdir -p "${TOOLS_DIR}"
  if [ ! -f "${TOOLS_DIR}/mkbootimg/mkbootimg.py" ]; then
    log "Cloning AOSP mkbootimg..."
    rm -rf "${TOOLS_DIR}/mkbootimg"
    git clone --depth=1 --single-branch "https://android.googlesource.com/platform/system/tools/mkbootimg" "${TOOLS_DIR}/mkbootimg"
  fi
  if [ ! -s "${TOOLS_DIR}/mkdtboimg.py" ]; then
    log "Fetching AOSP mkdtboimg.py..."
    rm -f "${TOOLS_DIR}/mkdtboimg.py"
    if ! (set -o pipefail; curl -fsSL --retry 5 --retry-all-errors --retry-delay 3 \
        "https://android.googlesource.com/platform/system/libufdt/+/refs/heads/main/utils/src/mkdtboimg.py?format=TEXT" \
        | base64 -d > "${TOOLS_DIR}/mkdtboimg.py"); then
      log "curl failed, cloning platform/system/libufdt fallback..."
      rm -rf "${TOOLS_DIR}/libufdt" "${TOOLS_DIR}/mkdtboimg.py"
      git clone --depth=1 --single-branch "https://android.googlesource.com/platform/system/libufdt" "${TOOLS_DIR}/libufdt"
      cp "${TOOLS_DIR}/libufdt/utils/src/mkdtboimg.py" "${TOOLS_DIR}/mkdtboimg.py"
    fi
    chmod +x "${TOOLS_DIR}/mkdtboimg.py"
  fi

  log "Building dtbo.img..."
  mapfile -t DTBO_FILES < <(find "${DIST_DIR}/dtbs" -maxdepth 1 -type f -name "*.dtbo" | sort)
  python3 "${TOOLS_DIR}/mkdtboimg.py" create "${DIST_DIR}/dtbo.img" --page_size=4096 "${DTBO_FILES[@]}"

  log "Concatenating sky base DTBs for vendor_boot dtb..."
  mapfile -t BASE_DTBS < <(find "${DIST_DIR}/dtbs" -maxdepth 1 -type f -name "*.dtb" | sort)
  cat "${BASE_DTBS[@]}" > "${DIST_DIR}/dtb"
  ls -lh "${DIST_DIR}/dtb"

  KVER="$(cat "${OUT_DIR}/include/config/kernel.release")"
  MOD_STAGE="${WORKDIR}/modstage"
  rm -rf "${MOD_STAGE}"
  log "Installing in-tree modules (${KVER}) for Gate 2..."
  make "${MAKE_ARGS[@]}" -j"${JOBS}" INSTALL_MOD_PATH="${MOD_STAGE}" INSTALL_MOD_STRIP=1 modules_install
  MOD_DIR="${MOD_STAGE}/lib/modules/${KVER}"
  [ -d "${MOD_DIR}" ] || { echo "ERROR: module staging dir missing: ${MOD_DIR}" >&2; exit 1; }
  log "Built in-tree modules: $(find "${MOD_DIR}" -name '*.ko' | wc -l)"

  if [ -z "${STOCK_BOOT_IMG}" ]; then
    [ -n "${STOCK_BOOT_URL}" ] || { echo "ERROR: bootimg target requires STOCK_BOOT_IMG or STOCK_BOOT_URL" >&2; exit 1; }
    STOCK_BOOT_IMG="${WORKDIR}/stock_boot.img"
    log "Downloading base boot.img..."
    curl -fsSL "${STOCK_BOOT_URL}" -o "${STOCK_BOOT_IMG}"
  fi
  if [ -z "${STOCK_VENDOR_BOOT_IMG}" ]; then
    [ -n "${STOCK_VENDOR_BOOT_URL}" ] || { echo "ERROR: bootimg target requires STOCK_VENDOR_BOOT_IMG or STOCK_VENDOR_BOOT_URL" >&2; exit 1; }
    STOCK_VENDOR_BOOT_IMG="${WORKDIR}/stock_vendor_boot.img"
    log "Downloading base vendor_boot.img..."
    curl -fsSL "${STOCK_VENDOR_BOOT_URL}" -o "${STOCK_VENDOR_BOOT_IMG}"
  fi

  # --- vendor_boot.img: keep base bootconfig/cmdline/header, swap dtb + modules ---
  SVBOOT_UNPACK="${WORKDIR}/stock_vboot_unpack"
  VRAM_STAGE="${WORKDIR}/vendor_ramdisk_stage"
  rm -rf "${SVBOOT_UNPACK}" "${VRAM_STAGE}"
  mkdir -p "${SVBOOT_UNPACK}" "${VRAM_STAGE}"
  log "Unpacking base vendor_boot.img..."
  VB_ARGS=()
  while IFS= read -r -d '' arg; do VB_ARGS+=("${arg}"); done < <(
    python3 "${TOOLS_DIR}/mkbootimg/unpack_bootimg.py" --boot_img "${STOCK_VENDOR_BOOT_IMG}" --out "${SVBOOT_UNPACK}" --format=mkbootimg -0
  )
  [ -f "${SVBOOT_UNPACK}/vendor_ramdisk00" ] || { echo "ERROR: base vendor_boot has no vendor_ramdisk00" >&2; exit 1; }
  lz4 -df "${SVBOOT_UNPACK}/vendor_ramdisk00" "${WORKDIR}/stock_vendor_ramdisk.cpio"
  (cd "${VRAM_STAGE}" && cpio -idmu --quiet < "${WORKDIR}/stock_vendor_ramdisk.cpio")

  python3 - "${BUILDER_DIR}/config/sm4450_73_vendor_boot_modules.load" "${MOD_DIR}" "${VRAM_STAGE}/lib/modules" <<'PYEOF'
import os, shutil, sys
list_file, mod_dir, out_dir = sys.argv[1:4]
ko_present = {}
for root, _, files in os.walk(mod_dir):
    for f in files:
        if f.endswith(".ko"):
            ko_present[f] = os.path.join(root, f)

deps = {}
dep_file = os.path.join(mod_dir, "modules.dep")
if os.path.exists(dep_file):
    for line in open(dep_file):
        line = line.strip()
        if ":" not in line:
            continue
        mod, rest = line.split(":", 1)
        deps[os.path.basename(mod.strip())] = [os.path.basename(x) for x in rest.split() if x.strip()]

seed, missing = [], []
for line in open(list_file):
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    ko = line if line.endswith(".ko") else line + ".ko"
    (seed if ko in ko_present else missing).append(ko)
print(f"[CHECK] seed modules present: {len(seed)}/{len(seed) + len(missing)}")
if missing:
    print("[WARN] missing seed modules: " + ", ".join(missing))

order, state = [], {}
def visit(m):
    if m in state or m not in ko_present:
        return
    state[m] = 1
    for d in deps.get(m, []):
        visit(d)
    state[m] = 2
    order.append(m)
for s in seed:
    visit(s)

shutil.rmtree(out_dir, ignore_errors=True)
os.makedirs(out_dir, exist_ok=True)
for m in order:
    shutil.copy2(ko_present[m], os.path.join(out_dir, m))
with open(os.path.join(out_dir, "modules.load"), "w") as out:
    for m in order:
        out.write(m + "\n")
with open(os.path.join(out_dir, "modules.dep"), "w") as out:
    for m in order:
        ds = [d for d in deps.get(m, []) if d in order]
        line = "/lib/modules/" + m + ":"
        if ds:
            line += " " + " ".join("/lib/modules/" + d for d in ds)
        out.write(line + "\n")
print(f"[CHECK] vendor_ramdisk staged {len(order)} modules (topo order)")
PYEOF
  if [ -f "${BUILDER_DIR}/config/modules.blocklist" ]; then
    cp -f "${BUILDER_DIR}/config/modules.blocklist" "${VRAM_STAGE}/lib/modules/modules.blocklist"
  fi

  # Pack ramdisk with lib/ before system/ and lz4 -l -12 -c (system/-first
  # ordering and --favor-decSpeed were observed kicking ABL straight to fastboot).
  chmod 0755 "${VRAM_STAGE}"
  (cd "${VRAM_STAGE}" && python3 -c '
import os, sys
def emit(path):
    sys.stdout.buffer.write(path.encode() + b"\0")
emit(".")
def walk_entry(top):
    if os.path.isdir(top) and not os.path.islink(top):
        for dirpath, dirnames, filenames in os.walk(top):
            dirnames.sort()
            filenames.sort()
            emit(dirpath)
            for name in dirnames:
                p = os.path.join(dirpath, name)
                if os.path.islink(p):
                    emit(p)
            for name in filenames:
                emit(os.path.join(dirpath, name))
    else:
        emit(top)
entries = sorted(os.listdir("."))
if "lib" in entries:
    walk_entry("lib")
for e in entries:
    if e != "lib":
        walk_entry(e)
' | cpio -o -0 -H newc -R 0:0 --quiet | lz4 -l -12 -c > "${SVBOOT_UNPACK}/vendor_ramdisk00")
  cp -f "${DIST_DIR}/dtb" "${SVBOOT_UNPACK}/dtb"

  log "Repacking vendor_boot.img (base header/cmdline + 7.3.5 dtb + 7.3.5 modules)..."
  python3 "${TOOLS_DIR}/mkbootimg/mkbootimg.py" "${VB_ARGS[@]}" --vendor_boot "${DIST_DIR}/vendor_boot.img"

  # --- boot.img: keep base header/os_version/ramdisk, swap kernel Image ---
  SBOOT_UNPACK="${WORKDIR}/stock_boot_unpack"
  rm -rf "${SBOOT_UNPACK}"
  mkdir -p "${SBOOT_UNPACK}"
  log "Unpacking base boot.img..."
  BOOT_ARGS=()
  while IFS= read -r -d '' arg; do BOOT_ARGS+=("${arg}"); done < <(
    python3 "${TOOLS_DIR}/mkbootimg/unpack_bootimg.py" --boot_img "${STOCK_BOOT_IMG}" --out "${SBOOT_UNPACK}" --format=mkbootimg -0
  )
  [ -f "${SBOOT_UNPACK}/kernel" ] || { echo "ERROR: base boot.img unpack failed" >&2; exit 1; }
  cp -f "${DIST_DIR}/Image" "${SBOOT_UNPACK}/kernel"
  log "Repacking boot.img (base header/ramdisk + 7.3.5 Image)..."
  python3 "${TOOLS_DIR}/mkbootimg/mkbootimg.py" "${BOOT_ARGS[@]}" --output "${DIST_DIR}/boot.img"

  if [ "${BUILD_TARGET}" = "phase61" ]; then
    rm -rf "${DIST_DIR}/in_tree_modules"
    cp -a "${VRAM_STAGE}/lib/modules" "${DIST_DIR}/in_tree_modules"
    if [ ! -f "${DIST_DIR}/in_tree_modules/mdt_loader.ko" ]; then
      MDT_KO="$(find "${MOD_DIR}" -name 'mdt_loader.ko' | head -n 1 || true)"
      [ -n "${MDT_KO}" ] && cp -f "${MDT_KO}" "${DIST_DIR}/in_tree_modules/"
    fi
    log "Exported in-tree modules for vendor_dlkm repack: $(find "${DIST_DIR}/in_tree_modules" -name '*.ko' | wc -l)"
  fi

  log "=== Building dsp-kernel (frpc-adsprpc.ko) ==="
  DSP_DIR="${WORKDIR}/modules/qcom/opensource/dsp-kernel"
  make "${MAKE_ARGS[@]}" -j"${JOBS}" -C "${WORKDIR}/kernel" M="${DSP_DIR}" DSP_ROOT="${DSP_DIR}" modules
  mkdir -p "${WORKDIR}/extra_oot"
  cp "${DSP_DIR}/frpc-adsprpc.ko" "${WORKDIR}/extra_oot/"

  log "=== Building bt-kernel (btpower.ko) ==="
  BT_DIR="${WORKDIR}/modules/qcom/opensource/bt-kernel"
  make "${MAKE_ARGS[@]}" -j"${JOBS}" -C "${WORKDIR}/kernel" M="${BT_DIR}/pwr" BT_ROOT="${BT_DIR}" CONFIG_MSM_BT_POWER=m modules
  cp "${BT_DIR}/pwr/btpower.ko" "${WORKDIR}/extra_oot/"

  OSS="${WORKDIR}/modules/qcom/opensource"
  # build_stack <name> <dir> [make args]: build one vendor driver set and keep its modules
  build_stack() {
    local name="$1" dir="$2"; shift 2
    log "=== Building ${name} ==="
    make "${MAKE_ARGS[@]}" -j"${JOBS}" -C "${WORKDIR}/kernel" M="${dir}" "$@" modules
    find "${dir}" -name '*.ko' -exec cp {} "${WORKDIR}/extra_oot/" \;
  }
  case " ${STACKS} " in *" audio "*)
    build_stack audio-kernel "${OSS}/audio-kernel" AUDIO_ROOT="${OSS}/audio-kernel" MODNAME=audio_dlkm CONFIG_SND_SOC_AUTO=n ;;
  esac
  case " ${STACKS} " in *" video "*)
    build_stack video-driver "${OSS}/video-driver" VIDEO_ROOT="${OSS}/video-driver" CONFIG_ARCH_PARROT=n CONFIG_ARCH_RAVELIN=y ;;
  esac
  case " ${STACKS} " in *" data "*)
    build_stack rmnet_mem "${OSS}/datarmnet-ext/mem"
    build_stack dataipa "${OSS}/dataipa/drivers/platform/msm" KBUILD_EXTRA_SYMBOLS="${OSS}/datarmnet-ext/mem/Module.symvers"
    build_stack datarmnet "${OSS}/datarmnet/core" \
      KBUILD_EXTRA_SYMBOLS="${OSS}/datarmnet-ext/mem/Module.symvers ${OSS}/dataipa/drivers/platform/msm/Module.symvers" ;;
  esac
  case " ${STACKS} " in *" camera "*)
    build_stack camera-kernel "${OSS}/camera-kernel" CAMERA_KERNEL_ROOT="${OSS}/camera-kernel" KERNEL_ROOT="${WORKDIR}/kernel" MODNAME=camera ;;
  esac
  ls "${WORKDIR}/extra_oot"
  llvm-strip --strip-debug "${WORKDIR}"/extra_oot/*.ko

  # test builds only: back to fastboot when the kernel crashes or hangs
  rm -rf "${WORKDIR}/guard"; cp -a "${BUILDER_DIR}/guard" "${WORKDIR}/guard"
  make "${MAKE_ARGS[@]}" -C "${WORKDIR}/kernel" M="${WORKDIR}/guard" modules
  llvm-strip --strip-debug "${WORKDIR}/guard/sky_guard.ko"

  bash "${BUILDER_DIR}/pack_sky.sh" "${WORKDIR}" "${DIST_DIR}" "${MOD_DIR}" "${TOOLS_DIR}"

  rm -f "${DIST_DIR}/dtb"
  log "Gate 2 images:"
  ls -lh "${DIST_DIR}/boot.img" "${DIST_DIR}/vendor_boot.img" "${DIST_DIR}/dtbo.img"
fi

log "ccache stats:"
ccache -s || true
ls -lh "${DIST_DIR}/"
if [ "${OOT_KGSL_RC}" -ne 0 ] || [ "${OOT_DISP_RC}" -ne 0 ]; then
  log "ERROR: OOT exit codes: oot_kgsl=${OOT_KGSL_RC} oot_display=${OOT_DISP_RC}"
  exit 1
fi
