# 走 GitHub Actions 出 IPA（Windows 全程操作）

你这台机器上还没有 `git`，第一步先把工具装上。

## 1. 装工具（只做一次）

```powershell
winget install --id Git.Git -e
winget install --id GitHub.cli -e
```

装完**关掉当前 PowerShell，重开一个**（环境变量才会生效），验证：

```powershell
git --version
gh --version
```

## 2. 登录 GitHub

```powershell
gh auth login
```

依次选：`GitHub.com` → `HTTPS` → `Login with a web browser`，会给你一个 8 位码，粘到浏览器里授权即可。

## 3. 建仓库并推上去

```powershell
cd "C:\Users\lxk\Doubao\chats\2026-12-06\new-chat-4\世界OL-妄想-iOS"
git init -b main
git add .
git commit -m "世界OL-妄想 iOS 工程"
gh repo create worldol-ios --private --source . --push
```

392MB / 15,034 个文件，上行 10Mbps 大约 5–6 分钟。单文件最大 38MB，没到 GitHub 100MB 单文件上限，不用开 LFS。

> 不想敲命令：装个 GitHub Desktop → Add local repository 指到上面这个目录 → Publish repository → 勾 `Keep this code private`，效果一样。

## 4. 等编译

推送完会自动开跑（workflow 挂在 `push: main` 上）。看进度：

<https://github.com/你的用户名/worldol-ios/actions>

首次 15–25 分钟：下 49MB 的 NodeMobile、编译、再把 392MB 资源打进 App 包，最后压 IPA。

## 5. 拿包

那次运行页面往下拉 → **Artifacts** → `WorldOL-unsigned-ipa`（zip，里面是一个约 200MB 的 `.ipa`）。

Artifact 必须登录 GitHub 才能下载，且默认保留 90 天。

## 6. 装机

未签名包，用你惯用的工具签：AltStore / Sideloadly / 爱思助手 / TrollStore（iOS 15.5 及以下）。免费开发者账号 7 天过期，到期重签。

## 额度

私有仓库免费 2000 分钟/月，**macOS 运行器按 ×10 计费**，一次构建 15–25 分钟 → 约扣 150–250 分钟额度，一个月够跑 8 次左右。仓库设成 public 不扣额度（代价是游戏资源公开）。

## 以后改游戏内容

只改 `game/` 下的文件（`server.mjs`、`client/*.js`、`data/*.json` 之类），然后：

```powershell
git add -A
git commit -m "改了什么"
git push
```

推上去就自动重新编译，产物还是从 Artifacts 拿。

## 构建失败的常见原因

- **卡在 `brew install xcodegen`**：GitHub 的 brew 有时很慢，等或重跑
- **`Code signing is required`**：`build-ipa.sh` 里的 `CODE_SIGNING_ALLOWED=NO` 那段被删了
- **Artifacts 里没 ipa**：翻 `xcodebuild` 报错，多半是 NodeMobile 没下全，重跑一次
- **编过了但装上白屏**：见 `构建说明.md` 的排错段，连 Mac 看 `[ios]` 日志