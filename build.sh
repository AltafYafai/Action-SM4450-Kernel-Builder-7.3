#!/usr/bin/env bash
set -euo pipefail

# Fast public builder for Xiaomi SM4450 (sky / parrot) android18-7.3-lts bring-up.
# Supports cloning private AltafYafai/android_kernel_xiaomi_sm4450_7.3 via KERNEL_REPO_TOKEN.

WORKDIR="${WORKDIR:-$(pwd)/work}"
OUT_DIR="${OUT_DIR:-${WORKDIR}/out}"
DIST_DIR="${DIST_DIR:-$(pwd)/dist}"
TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-${WORKDIR}/toolchain}"

KERNEL_REPO_SLUG="${KERNEL_REPO_SLUG:-AltafYafai/android_kernel_xiaomi_sm4450_7.3}"
KERNEL_BRANCH="${KERNEL_BRANCH:-bringup/android18-7.3}"
DTS_REPO="${DTS_REPO:-https://github.com/AltafYafai/android_kernel_xiaomi_sm4450-devicetrees.git}"
DTS_BRANCH="${DTS_BRANCH:-lineage-24.0}"
LTO_MODE="${LTO_MODE:-none}"            # none | thin | full
BUILD_TARGET="${BUILD_TARGET:-bringup}" # drivers_only | bringup | image_only
CLANG_TAG="${CLANG_TAG:-clang-r596125}"
CLANG_REF="${CLANG_REF:-refs/tags/android-17.0.0_r2}"
EXTRA_TARGETS="${EXTRA_TARGETS:-}"

# Deterministic timestamps & maximum ccache hit rate
export KBUILD_BUILD_TIMESTAMP="0"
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

# 2b. Clone devicetrees for sky DTB/DTBO compilation
if [ ! -d "${WORKDIR}/devicetrees/.git" ]; then
  log "Cloning devicetrees (${DTS_BRANCH})..."
  git clone --depth=1 --single-branch -b "${DTS_BRANCH}" "${DTS_REPO}" "${WORKDIR}/devicetrees"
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

make "${MAKE_ARGS[@]}" -j"${JOBS}" olddefconfig

log "Resolved SM4450 bring-up config symbols:"
grep -E "CONFIG_(ARCH_PARROT|ARCH_RAVELIN|PINCTRL_PARROT|PINCTRL_RAVELIN|INTERCONNECT_QCOM_PARROT|INTERCONNECT_QCOM_RAVELIN|SM_VIDEOCC_PARROT|SM_GCC_4450|QCOM_RPMH|QCOM_COMMAND_DB)=" "${OUT_DIR}/.config" || true

# 4. Build
PORTED_DRIVERS=(
  "drivers/pinctrl/qcom/pinctrl-parrot.o"
  "drivers/pinctrl/qcom/pinctrl-ravelin.o"
  "drivers/interconnect/qcom/parrot.o"
  "drivers/interconnect/qcom/ravelin.o"
  "drivers/clk/qcom/videocc-parrot.o"
)

case "${BUILD_TARGET}" in
  drivers_only)
    log "Fast check: preparing headers + building ported drivers & DTB only..."
    make "${MAKE_ARGS[@]}" -j"${JOBS}" modules_prepare qcom/sm4450-qrd.dtb "${PORTED_DRIVERS[@]}" ${EXTRA_TARGETS}
    cp -f "${OUT_DIR}/arch/arm64/boot/dts/qcom/sm4450-qrd.dtb" "${DIST_DIR}/"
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
esac

log "Building sky DTBs/DTBOs against 7.3.5 headers..."
mkdir -p "${DIST_DIR}/dtbs"
DTC_FLAGS=(-Wno-unit_address_vs_reg -Wno-avoid_unnecessary_addr_size -Wno-alias_paths -Wno-unique_unit_address -Wno-interrupt_provider -Wno-graph_child_address)
for base in ravelin-sky-base.dts ravelin-sky-4gb-base.dts; do
  cpp -nostdinc -I"${WORKDIR}/kernel/include" -I"${WORKDIR}/devicetrees/qcom" -I"${WORKDIR}/devicetrees" -undef -x assembler-with-cpp \
    "${WORKDIR}/devicetrees/qcom/${base}" "${WORKDIR}/out/${base}.pre"
  dtc -I dts -O dtb "${DTC_FLAGS[@]}" -o "${DIST_DIR}/dtbs/${base%.dts}.dtb" "${WORKDIR}/out/${base}.pre"
done
for ov in ravelin-sky-overlay.dtso ravelin-sky-4gb-overlay.dtso; do
  cpp -nostdinc -I"${WORKDIR}/kernel/include" -I"${WORKDIR}/devicetrees/qcom" -I"${WORKDIR}/devicetrees" -undef -x assembler-with-cpp \
    "${WORKDIR}/devicetrees/qcom/${ov}" "${WORKDIR}/out/${ov}.pre"
  dtc -@ -I dts -O dtb "${DTC_FLAGS[@]}" -o "${DIST_DIR}/dtbs/${ov%.dtso}.dtbo" "${WORKDIR}/out/${ov}.pre"
done
ls -lh "${DIST_DIR}/dtbs/"

log "ccache stats:"
ccache -s || true
ls -lh "${DIST_DIR}/"
