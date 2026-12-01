# 用 GitHub 云端 Mac 打出 .ipa

这个方案可行：GitHub Actions 提供免费的 macOS 机器（自带 Xcode），把工程传上去，网页点一下 Run，它在云端编译、用你的企业证书签名，最后把 `.ipa` 当附件下载下来。你这台 Mac 不用装 Xcode。

工程里已带好 `.github/workflows/build-ipa.yml`，上传仓库后 Actions 里会直接出现 `build-ipa` 工作流。

## 先想清楚风险（这一段别跳过）

企业证书的私钥一旦外泄，任何人都能用你公司的名义签 App，后果是证书被吊销、已装的应用全部失效。所以：

- 仓库一定设成 **Private**
- 证书密码、p12、描述文件只放 **Repository Secrets**，不要写进任何文件、不要提交
- 打完包立刻去 Settings → Secrets 把 6 个 secret 删掉，需要再建
- 更稳的做法：专门为 CI 生成一张新的分发证书，用完在开发者后台吊销，不影响你原来的证书

## 你需要准备的 4 个文件/值

1. `cert.p12`：企业分发证书 + 私钥（从钥匙串导出，导出时设一个密码）
2. `xxx.mobileprovision`：企业 In-House 描述文件
3. Team ID：10 位，证书名括号里
4. Bundle ID：`com.yizhan.tearoom`，要和描述文件的 App ID 一致

## 第一步：传到 GitHub

1. 登录 github.com，右上角 `+` → New repository，名字随意（如 `tearoom-app`），选 **Private**，不要勾 README
2. 进仓库 → `Add file` → `Upload files`，把 `茶室智能体` 文件夹里的内容整体拖进去（要包含隐藏目录 `.github`，它会带出工作流）
3. 如果拖完 Actions 里没有 `build-ipa`：进 `Add file` → `Create new file`，文件名填 `.github/workflows/build-ipa.yml`，把工程根目录 `build-ipa.yml` 的内容整段粘进去，提交

## 第二步：在 Mac 上取 base64 和 UUID

终端里逐条跑（把文件名换成你的）：

```bash
base64 -i cert.p12 | pbcopy
base64 -i xxx.mobileprovision | pbcopy

# 取描述文件 UUID
security cms -D -i xxx.mobileprovision > /tmp/p.plist
/usr/libexec/PlistBuddy -c "Print :UUID" /tmp/p.plist
/usr/libexec/PlistBuddy -c "Print :Name" /tmp/p.plist
```

第一条执行完剪贴板里就是 p12 的 base64，第二条是描述文件的 base64；后两条打印 UUID（一串十六进制）和名字。

## 第三步：填 6 个 Secrets

仓库 → Settings → Secrets and variables → Actions → New repository secret，逐个建：

- `CERT_P12_BASE64`：第一步复制的那串
- `CERT_PASSWORD`：导出 p12 时设的密码
- `PROFILE_BASE64`：描述文件的 base64
- `PROFILE_UUID`：刚打印的 UUID
- `TEAM_ID`：10 位团队 ID
- `BUNDLE_ID`：`com.yizhan.tearoom`

## 第四步：跑

仓库 → Actions → 左侧 `build-ipa` → 右侧 `Run workflow` → 绿色按钮。约 5–10 分钟。

跑完在这次的运行页面底部 **Artifacts** 里下载 `TeaRoom-ipa`，解压得到 `TeaRoom.ipa`。

## 第五步：装到 iPhone

企业包可以走 OTA：把 ipa 和一个 `manifest.plist` 放到任意 https 地址，用 `itms-services://?action=download-manifest&url=...` 打开安装；临时测试直接用 Apple Configurator 2 把 ipa 拖到设备上更快。

## 常见报错

- `No signing certificate "Apple Distribution" found`：p12 里只有证书没私钥，重新从钥匙串导出（要选「证书 + 私钥」）
- `Provisioning profile doesn't include signing certificate`：描述文件和证书不是一对，去后台重建
- `CSSMERR_TP_NOT_TRUSTED`：中间证书没导进去，工作流里已自动补 WWDR，如果还报就把 AppleWWDRCAG3 装到你钥匙串
- `doesn't match the app identifier`：`BUNDLE_ID` 和描述文件 App ID 不一致，改成一致或用通配符描述文件
- 卡在 `Waiting for a runner`：免费额度排队，换个时段再跑

## 额度

Private 仓库每月 2000 分钟免费，macOS 机器按 10 倍计费，一次构建约 5–10 分钟 → 实际扣 50–100 分钟。一个月打十几次完全够。
