#!/bin/bash
# 双击运行：自动找企业分发证书和描述文件，然后调用 build_ipa.sh 出包
# 如果双击被系统拦，右键 → 打开；或在终端执行：bash 一键打包.command

cd "$(dirname "$0")" || exit 1
BUNDLE_ID="${BUNDLE_ID:-com.yizhan.tearoom}"

echo "================================"
echo " 茶室 App · 一键出包"
echo " Bundle ID: $BUNDLE_ID"
echo "================================"
echo

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 没找到 Xcode。请先安装 Xcode 并执行：sudo xcode-select -s /Applications/Xcode.app"
  read -r -p "按回车关闭…" _
  exit 1
fi
xcodebuild -version
echo

# ---------- 1. 找签名证书 ----------
echo "== 钥匙串里的签名证书 =="
security find-identity -v -p codesigning
echo

CERT_LINE=$(security find-identity -v -p codesigning | grep -i "Distribution" | head -1)
[ -z "$CERT_LINE" ] && CERT_LINE=$(security find-identity -v -p codesigning | grep -i "Development" | head -1)

if [ -z "$CERT_LINE" ]; then
  echo "❌ 钥匙串里没有可用的签名证书。请先在 Xcode → Settings → Accounts 登录，或导入 .p12 证书。"
  read -r -p "按回车关闭…" _
  exit 1
fi

IDENTITY=$(printf '%s\n' "$CERT_LINE" | sed -n 's/.*"\(.*\)".*/\1/p')
TEAM_ID=$(printf '%s\n' "$CERT_LINE" | sed -n 's/.*(\([A-Z0-9][A-Z0-9]*\)).*/\1/p')
echo "选中证书：$IDENTITY"
echo "TEAM_ID：$TEAM_ID"
echo

if [ -z "$TEAM_ID" ]; then
  read -r -p "没解析出 TEAM_ID，请手动输入 10 位团队 ID：" TEAM_ID
fi

# ---------- 2. 找匹配的描述文件 ----------
echo "== 扫描本机描述文件 =="
PROFILE_DIR="$HOME/Library/MobileDevice/Provisioning Profiles"
ENTERPRISE_PROFILE=""
NORMAL_PROFILE=""

if [ -d "$PROFILE_DIR" ]; then
  for f in "$PROFILE_DIR"/*.mobileprovision; do
    [ -e "$f" ] || continue
    tmp=$(mktemp)
    if ! security cms -D -i "$f" > "$tmp" 2>/dev/null; then
      rm -f "$tmp"; continue
    fi
    pteam=$(/usr/libexec/PlistBuddy -c "Print :TeamIdentifier:0" "$tmp" 2>/dev/null)
    pname=$(/usr/libexec/PlistBuddy -c "Print :Name" "$tmp" 2>/dev/null)
    appid=$(/usr/libexec/PlistBuddy -c "Print :Entitlements:application-identifier" "$tmp" 2>/dev/null)
    alldev=$(/usr/libexec/PlistBuddy -c "Print :ProvisionsAllDevices" "$tmp" 2>/dev/null)
    exp=$(/usr/libexec/PlistBuddy -c "Print :ExpirationDate" "$tmp" 2>/dev/null)
    rm -f "$tmp"

    [ "$pteam" = "$TEAM_ID" ] || continue

    # App ID 匹配：精确、通配前缀、或 * 通配
    case "$appid" in
      "$TEAM_ID.$BUNDLE_ID"|"$TEAM_ID."*|"*") ;;
      *) continue ;;
    esac

    echo "  · $pname  [appid=$appid]  [到期=$exp]  $([ "$alldev" = "true" ] && echo 企业分发 || echo 普通描述文件)"
    if [ "$alldev" = "true" ] && [ -z "$ENTERPRISE_PROFILE" ]; then
      ENTERPRISE_PROFILE="$pname"
    fi
    if [ -z "$NORMAL_PROFILE" ]; then
      NORMAL_PROFILE="$pname"
    fi
  done
fi

if [ -n "$ENTERPRISE_PROFILE" ]; then
  PROFILE="$ENTERPRISE_PROFILE"
  METHOD="enterprise"
elif [ -n "$NORMAL_PROFILE" ]; then
  PROFILE="$NORMAL_PROFILE"
  METHOD="development"
  echo
  echo "⚠️ 没找到企业分发（In-House）描述文件，改用普通描述文件（development，仅本机/已登记设备可装）。"
else
  PROFILE=""
fi

# ---------- 3. 出包 ----------
echo
if [ -n "$PROFILE" ]; then
  echo "使用描述文件：$PROFILE（method=$METHOD）"
  echo
  TEAM_ID="$TEAM_ID" BUNDLE_ID="$BUNDLE_ID" METHOD="$METHOD" \
  IDENTITY="$IDENTITY" PROFILE="$PROFILE" \
  ./build_ipa.sh
  STATUS=$?
else
  echo "没找到匹配的描述文件，尝试自动签名（Xcode 账号里需有该 Team 的分发权限）…"
  echo
  TEAM_ID="$TEAM_ID" BUNDLE_ID="$BUNDLE_ID" METHOD="enterprise" \
  ./build_ipa.sh
  STATUS=$?
fi
echo
if [ $STATUS -eq 0 ]; then
  echo "✅ 打包完成，ipa 在：$(pwd)/build/ipa/"
else
  echo "❌ 打包失败（退出码 $STATUS）。把上面的报错发我，或按《打包说明.md》对照排查。"
fi
read -r -p "按回车关闭窗口…" _
