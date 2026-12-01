#!/bin/bash
# 一键把 TeaRoom 打成 .ipa（在装有 Xcode 的 Mac 上运行）
#
# 用法示例：
#   自动签名（Xcode 里已登录开发者账号）：
#     TEAM_ID=ABCDE12345 METHOD=development ./build_ipa.sh
#   企业证书 + 手动指定描述文件：
#     TEAM_ID=ABCDE12345 METHOD=enterprise \
#     IDENTITY="Apple Distribution: 某某公司 (ABCDE12345)" \
#     PROFILE="茶室企业分发" ./build_ipa.sh
#
# 可选环境变量：
#   BUNDLE_ID  默认 com.yizhan.tearoom（必须和描述文件里的 App ID 一致）
#   METHOD     development / ad-hoc / enterprise / app-store（默认 development）
#   IDENTITY   签名证书名称，设置后走手动签名
#   PROFILE    描述文件名（Xcode 里显示的名字，或 UUID），手动签名时必填

set -euo pipefail
cd "$(dirname "$0")"

BUNDLE_ID="${BUNDLE_ID:-com.yizhan.tearoom}"
TEAM_ID="${TEAM_ID:-}"
METHOD="${METHOD:-development}"
IDENTITY="${IDENTITY:-}"
PROFILE="${PROFILE:-}"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 没有找到 xcodebuild。请先安装 Xcode，并执行：sudo xcode-select -s /Applications/Xcode.app"
  exit 1
fi

echo "== Xcode 版本 =="
xcodebuild -version
echo
echo "== 钥匙串里可用的签名证书 =="
security find-identity -v -p codesigning || true
echo
echo "== 本机已安装的描述文件 =="
ls -1 "$HOME/Library/MobileDevice/Provisioning Profiles" 2>/dev/null | tail -5 || echo "（没找到描述文件目录）"
echo

if [ -z "$TEAM_ID" ]; then
  echo "❌ 缺少 TEAM_ID（10 位团队 ID，在上面的证书名称括号里，或 developer.apple.com 的 Membership 页）。"
  echo "   例：TEAM_ID=ABCDE12345 METHOD=enterprise ./build_ipa.sh"
  exit 1
fi

rm -rf build
mkdir -p build/ipa

SIGN_ARGS=()
if [ -n "$IDENTITY" ]; then
  if [ -z "$PROFILE" ]; then
    echo "❌ 手动签名需要同时给出 PROFILE（描述文件名）。"
    exit 1
  fi
  SIGN_ARGS=(
    "CODE_SIGN_STYLE=Manual"
    "CODE_SIGN_IDENTITY=$IDENTITY"
    "PROVISIONING_PROFILE_SPECIFIER=$PROFILE"
  )
else
  SIGN_ARGS=("CODE_SIGN_STYLE=Automatic")
fi

echo "== 1/2 归档（Archive） =="
xcodebuild \
  -project TeaRoomApp.xcodeproj \
  -scheme TeaRoom \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/TeaRoom.xcarchive \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID" \
  "${SIGN_ARGS[@]}" \
  -allowProvisioningUpdates \
  archive

echo
echo "== 2/2 导出 ipa（method=$METHOD） =="
cat > build/ExportOptions.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict/>
</plist>
PLIST

PB=/usr/libexec/PlistBuddy
$PB -c "Add :method string $METHOD" build/ExportOptions.plist
$PB -c "Add :teamID string $TEAM_ID" build/ExportOptions.plist
$PB -c "Add :destination string export" build/ExportOptions.plist
$PB -c "Add :compileBitcode bool false" build/ExportOptions.plist
$PB -c "Add :stripSwiftSymbols bool true" build/ExportOptions.plist

if [ -n "$IDENTITY" ]; then
  $PB -c "Add :signingStyle string manual" build/ExportOptions.plist
  $PB -c "Add :provisioningProfiles dict" build/ExportOptions.plist
  $PB -c "Add :provisioningProfiles:$BUNDLE_ID string $PROFILE" build/ExportOptions.plist
else
  $PB -c "Add :signingStyle string automatic" build/ExportOptions.plist
fi

xcodebuild \
  -exportArchive \
  -archivePath build/TeaRoom.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/ipa \
  -allowProvisioningUpdates

echo
IPA=$(ls build/ipa/*.ipa 2>/dev/null | head -1 || true)
if [ -z "$IPA" ]; then
  echo "❌ 没导出 ipa。常见原因：描述文件的 App ID 与 BUNDLE_ID 不一致、证书类型与 METHOD 不匹配、或该 Apple ID 没有分发权限。"
  echo "   可以先打开 TeaRoomApp.xcodeproj，在 Signing & Capabilities 里看红字提示。"
  exit 1
fi

echo "✅ 完成：$(pwd)/$IPA"
echo "   大小：$(du -h "$IPA" | cut -f1)"
echo "   安装：开发版用 Xcode → Window → Devices 拖入；企业版可上 OTA 分发页或 Apple Configurator。"
