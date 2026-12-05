# wechat-multi-pro

macOS 微信多开工具（Pro 版），基于 [joeseesun/qiaomu-wechat-multi](https://github.com/joeseesun/wechat-multi)（「小绿书」）改进。

通过复制 `WeChat.app`、写入独立 Bundle ID 并 ad-hoc 重签名，实现同时登录多个微信账号。本版重点修复了上游的两个结构性问题，并补充了外置磁盘迁移方案。

## 特性

- **多开任意数量**：`multi N` 一键创建 N 个副本
- **固定 Bundle ID（核心改进）**：副本的 Bundle ID 由**副本名 hash** 生成，重建/更新后 ID 不变，聊天数据容器始终跟着副本走，不再产生孤儿容器
- **启动前数据目录检查**：启动副本前自动检查其数据目录状态——若数据目录是失效的软链接（外置盘未挂载），拒绝启动并提示，避免微信在异常状态下写入
- **更新后平滑重建**：微信升级后 `rebuild` 重建全部副本，聊天数据不丢
- **通用**：无任何硬编码盘符/路径，支持任意数量的副本与任意外置盘

## 与上游的差异

| 问题 | 上游 `qiaomu-wechat-multi` | 本版 |
|---|---|---|
| Bundle ID 生成 | `$RANDOM`，每次 `rebuild` 换新 ID → 旧容器全部变孤儿（可能堆积十几 GB 无用数据） | 副本名 `md5` 前 8 位 → 同名副本永远对应同一容器 |
| `multi N` 启动 | `start_apps` 开头 `shift` 吞掉第一个参数 → 只启动 N-1 个 | 已修复，启动全部 |
| `--force` 参数 | 放在首位会被当作未知子命令 | 先剥离再解析 |
| 外置盘 / 数据目录 | 无检查 | 启动前检查数据目录（软链接）可达性 |
| 外置盘迁移 | 无 | 配套独立项目 [wechat-data-migrate](https://github.com/Journey17/wechat-data-migrate) |

## 系统要求

- macOS（Intel / Apple Silicon）
- 已安装官方微信（`/Applications/WeChat.app`）
- 具备 `ditto`、`codesign`、`xattr`、`/usr/libexec/PlistBuddy`（macOS 自带）

## 快速开始

```bash
git clone https://github.com/Journey17/wechat-multi-pro.git
cd wechat-multi-pro

# 双开（创建 小微信.app 并启动）
sudo ./scripts/wechat-multi.sh auto --force

# 创建 3 个副本（小微信1/2/3.app）
sudo ./scripts/wechat-multi.sh multi 3 --force

# 微信更新后重建所有副本（聊天数据保留）
sudo ./scripts/wechat-multi.sh rebuild --force
```

> 脚本需要 `sudo`：会写入 `/Applications` 并重新签名。

## 命令一览

| 命令 | 作用 |
|---|---|
| `setup` | 创建 `小微信.app`（不启动） |
| `start` | 启动主微信 + `小微信.app` |
| `auto` | 创建 `小微信.app` 并启动（含主微信） |
| `multi N` | 创建并启动 N 个副本 |
| `rebuild` | 微信更新后重建全部副本，数据保留 |
| `kill` | 关闭所有微信进程 |

所有命令均可追加 `--force` 跳过删除确认。

## 数据目录

每个副本的数据存放在：

```
~/Library/Containers/com.tencent.xinWeChat.dual.<8位hash>/
```

Bundle ID 由副本名生成（`md5("小微信1.app")` 的前 8 位），因此：

- 重建副本（`rebuild`）不会改变容器，聊天数据原地保留
- **修改副本名会得到新容器**，旧数据变成孤儿，请勿随意改名

## 迁移数据到外置盘

副本数据较大时，可以把数据目录迁移到外置 APFS 卷。这部分已拆分为独立项目，功能更完整：

**👉 [wechat-data-migrate](https://github.com/Journey17/wechat-data-migrate)** — 软链接方案，带 `plan` / `apply` / `verify` / `rollback` 子命令，主微信与多开副本通用。

迁移后 `rebuild` 完全不受影响，启动检查会自动识别断链状态。

## 注意事项

- **不要修改副本名**：副本名决定 Bundle ID 与容器路径，改名 = 新容器 = 旧数据变孤儿
- **启动前确认外置盘已挂载**（如使用了迁移方案）；直接用 Finder 启动副本时会绕过脚本检查
- **ad-hoc 重签的副本不会自动更新**，微信升级后需手动 `rebuild`
- 本工具不注入、不修改微信二进制，仅复制 App 并重签名
- 经 ad-hoc 重签的副本，登录风控、支付等功能可能出现异常，属正常现象

## Credits

- 原始项目：[joeseesun/qiaomu-wechat-multi](https://github.com/joeseesun/wechat-multi)（MIT），作者 joeseesun（向阳乔木）
- 本版的固定 Bundle ID 方案与启动前检查为改进部分；外置盘迁移教程独立为 [wechat-data-migrate](https://github.com/Journey17/wechat-data-migrate) 项目

## ⚠️ 免责声明

本项目仅供**个人使用、参考和学习**，开源免费，不产生任何盈利。

- 使用本项目涉及 App 副本、重签名、数据目录、软链接等操作，**作者不对数据安全负责**。请在操作前自行备份原始数据（Time Machine 或手动拷贝）。
- 如遇到任何以本项目名义**收费、售卖、代安装、付费支持**等行为，**均与作者无关**，请注意甄别、谨防上当。

完整声明：[DISCLAIMER.md](DISCLAIMER.md)

## License

[MIT](LICENSE)