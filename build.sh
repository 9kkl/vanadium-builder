#!/usr/bin/env bash
set -euo pipefail

root=$PWD
git clone --depth=1 --single-branch -b vanadium/downstream \
  https://gitlab.com/vanadium-oss/msm8953/moto/sanders/Trees/msm-4.19.git kernel
cd kernel
hash=$(git rev-parse --short=8 HEAD)
zip="vanadium-${hash}-sksu.zip"
git log -1 --oneline
curl -fLSs "https://raw.githubusercontent.com/doubledashdot/sKernelSU/master/kernel/setup.sh" | bash -s master
test -f drivers/kernelsu/Kconfig
test "$(git -C KernelSU branch --show-current)" = master
git -C KernelSU log -1 --oneline

export ARCH=arm64 LLVM=1 LLVM_IAS=1
export CROSS_COMPILE=aarch64-linux-gnu- CROSS_COMPILE_ARM32=arm-linux-gnueabi-
export KBUILD_BUILD_USER=vanadium KBUILD_BUILD_HOST=sanders
make O=out vendor/sanders_defconfig
scripts/config --file out/.config -e KSU
make O=out olddefconfig
grep -Fx CONFIG_KSU=y out/.config
make -j"$(nproc)" O=out Image.gz dtbs
grep -w kernelsu_init out/System.map
boot=out/arch/arm64/boot
mkdir "$root/dtbs"
cp "$boot"/dts/vendor/qcom/msm8953-sanders-p{1..4}.dtb "$root/dtbs/"
cp "$boot/Image.gz" "$root/"
cd "$root"

curl -fsSL https://raw.githubusercontent.com/LineageOS/android_system_tools_dtbtool/ffd4bcb0e07a135e9bb65b07e33f6c8f5f1c47b9/dtbtool.c -o dtbtool.c
gcc -O2 dtbtool.c -o dtbTool
mkdir ak3
curl -fsSL https://codeload.github.com/Sanders-Revived/AnyKernel3/tar.gz/9af65c939887aa496bf4eb2c28d0bff97101f828 | tar xz -C ak3 --strip-components=1
./dtbTool -s 2048 -p /usr/bin/ -o ak3/dt dtbs/
test "$(head -c4 ak3/dt)" = QCDT
gzip -t Image.gz
mv Image.gz ak3/
cd ak3
sed -i "s/^kernel.string=.*/kernel.string=Vanadium $hash sKernelSU/" anykernel.sh
grep -Fx device.name1=sanders anykernel.sh
chmod +x META-INF/com/google/android/update-binary tools/*
zip -qr "$root/$zip" META-INF tools anykernel.sh Image.gz dt
cd "$root"
unzip -tq "$zip"
sha256sum "$zip" | tee -a "$GITHUB_STEP_SUMMARY"
echo "zip=$zip" >> "$GITHUB_OUTPUT"
