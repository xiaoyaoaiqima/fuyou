#!/bin/zsh
# 构建蜉蝣（Fuyou）：编译 → 打包 → ad-hoc 签名。默认接着安装并重启。
#
#   ./build.sh                                     构建、安装到 /Applications、重启
#   ./build.sh --build-only                        只构建，产物在 build/Fuyou.app
#   ARCHS="arm64 x86_64" ./build.sh --build-only    Intel + Apple 芯片通用包
#   MIN_OS=15.0 ./build.sh                         提高最低系统版本（默认 14.0）
#   INSTALL_DIR=~/Applications ./build.sh          装到用户目录
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME=Fuyou
BUNDLE_ID=com.xiaoyaoaiqima.fuyou
APP=build/$APP_NAME.app
MIN_OS=${MIN_OS:-14.0}
ARCHS=${ARCHS:-$(uname -m)}
MODE=${1:-}

typeset -a arches objects
arches=(${=ARCHS})

rm -rf build
mkdir -p $APP/Contents/MacOS
for arch in $arches; do
  mkdir -p build/obj/$arch
  swiftc -O -target $arch-apple-macos$MIN_OS Sources/*.swift -o build/obj/$arch/$APP_NAME
  objects+=(build/obj/$arch/$APP_NAME)
done
if (( ${#arches[@]} > 1 )); then
  xcrun lipo -create $objects -output $APP/Contents/MacOS/$APP_NAME
else
  mv $objects[1] $APP/Contents/MacOS/$APP_NAME
fi
cp Resources/Info.plist $APP/Contents/
mkdir -p $APP/Contents/Resources
cp Resources/Fuyou.icns $APP/Contents/Resources/
printf APPL > $APP/Contents/PkgInfo
codesign --force --sign - $APP
codesign --verify --strict $APP
echo "构建完成：$APP（架构 ${arches[*]}，最低 macOS $MIN_OS）"

[[ "$MODE" == "--build-only" ]] && exit 0

INSTALL_DIR=${INSTALL_DIR:-/Applications}

# 已在运行先正常退出（走 applicationWillTerminate 落盘），再覆盖安装
if pgrep -x $APP_NAME >/dev/null; then
  osascript -e "tell application id \"$BUNDLE_ID\" to quit" 2>/dev/null || true
  for i in {1..30}; do pgrep -x $APP_NAME >/dev/null || break; sleep 0.1; done
fi
rm -rf $INSTALL_DIR/$APP_NAME.app
ditto $APP $INSTALL_DIR/$APP_NAME.app
# 刚替换完 bundle，LaunchServices 的记录可能还没刷新（表现为 -600），重试几次
for i in {1..6}; do
  open -a $INSTALL_DIR/$APP_NAME.app 2>/dev/null && break
  sleep 0.5
done
pgrep -x $APP_NAME >/dev/null || { echo "启动失败，请手动打开 $INSTALL_DIR/$APP_NAME.app"; exit 1; }
echo "已安装并启动：$INSTALL_DIR/$APP_NAME.app"
