#!/bin/zsh
# 构建应用 + 生成 DMG：build/Xiaomi 键盘.app、build/XiaomiKeyboard-<版本>.dmg
set -e
cd "$(dirname "$0")"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
APP="build/Xiaomi 键盘.app"
DMG="build/XiaomiKeyboard-$VERSION.dmg"
rm -rf build dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -parse-as-library -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o "$APP/Contents/MacOS/XiaomiKeyboard"
cp Info.plist "$APP/Contents/Info.plist"

# 首次构建时生成应用图标（之后复用 tools/AppIcon.icns）
if [ ! -f tools/AppIcon.icns ]; then
  mkdir -p build/AppIcon.iconset
  swiftc tools/make-icon.swift -o build/make-icon
  build/make-icon build/AppIcon.iconset tools/XiaomiLogo.png
  iconutil -c icns build/AppIcon.iconset -o tools/AppIcon.icns
fi
cp tools/AppIcon.icns "$APP/Contents/Resources/"
# 用 Apple Development 身份签名：Team ID 稳定，辅助功能 / 输入监控 授权在重建后依然有效。
# 签名身份哈希不入库（个人隐私），从环境变量 XK_SIGN_ID 读取；未设置时自动从本机钥匙串查找。
if [ -n "$XK_SIGN_ID" ]; then
  SIGN_ID="$XK_SIGN_ID"
else
  SIGN_ID=$(security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" | head -1 | awk -F'"' '{print $2}')
fi
if [ -n "$SIGN_ID" ]; then
  codesign --force --sign "$SIGN_ID" "$APP"
else
  echo "警告：未找到 Apple Development 签名身份，生成未签名版本（ad-hoc）"
  codesign --force --sign - "$APP"
fi

# 打包 DMG（含「应用程序」快捷方式，拖拽安装）
mkdir -p dist
cp -R "$APP" dist/
ln -sfn /Applications dist/Applications
hdiutil create -quiet -volname "Xiaomi 键盘" -srcfolder dist -ov -format UDZO "$DMG"
rm -rf dist

# 覆写桌面副本：先备好新版，再替换；旧版移入项目根目录备份（build 会被清空，故不放 build 内）
DESKTOP="$HOME/Desktop"
BAK=".desktop-prev"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/Xiaomi 键盘.app"
cp "$DMG" "$STAGE/$(basename "$DMG")"
# 清除系统写入的授权残留属性，避免旧 token 阻止新版弹出授权请求
xattr -c "$STAGE/Xiaomi 键盘.app" 2>/dev/null || true
xattr -c "$STAGE/$(basename "$DMG")" 2>/dev/null || true
# 新版就绪后，备份旧版并原子替换（mv 在同一磁盘上是原子操作）
mkdir -p "$BAK"
# 先清掉上一轮备份，避免 mv 把目录移进同名已存在目录导致 "Directory not empty"
rm -rf "$BAK/Xiaomi 键盘.app"
rm -f "$BAK"/XiaomiKeyboard-*.dmg
[ -e "$DESKTOP/Xiaomi 键盘.app" ] && mv -f "$DESKTOP/Xiaomi 键盘.app" "$BAK/Xiaomi 键盘.app"
for f in "$DESKTOP"/XiaomiKeyboard-*.dmg; do [ -e "$f" ] && mv -f "$f" "$BAK/"; done
mv -f "$STAGE/Xiaomi 键盘.app" "$DESKTOP/"
mv -f "$STAGE/$(basename "$DMG")" "$DESKTOP/"
rm -rf "$STAGE"

echo "已生成：$PWD/$APP"
echo "已生成：$PWD/$DMG"
echo "已覆写桌面：$DESKTOP/Xiaomi 键盘.app、$DESKTOP/$(basename "$DMG")"
