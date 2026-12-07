# WeChat Multi-Instance Pro

macOS 微信多开工具（Pro 版）。基于 [joeseesun/qiaomu-wechat-multi](https://github.com/joeseesun/wechat-multi) 改进：固定 Bundle ID、启动前数据目录检查、支持外置盘迁移。

## 命令速查

| 用户说 | 执行命令 |
| --- | --- |
| "打开两个微信" / "微信双开" | `sudo ./scripts/wechat-multi.sh auto --force` |
| "打开 N 个微信" / "微信多开 N 个" | `sudo ./scripts/wechat-multi.sh multi N --force` |
| "再开一个微信" | `open -n /Applications/小微信.app`（`multi N` 模式请改为 `小微信1.app` 等） |
| "微信更新了，重建多开" / "修复微信多开" | `sudo ./scripts/wechat-multi.sh rebuild --force` |
| "关闭所有微信（含主微信）" | `sudo ./scripts/wechat-multi.sh kill` |

## 关键说明

- 所有管理命令需要 `sudo`（写入 `/Applications`、重新签名）
- 副本名为 `小微信.app`（双开）或 `小微信1.app`、`小微信2.app`…（多开）
- 微信升级后副本会失效，运行 `rebuild` 重建；**聊天数据保留**（Bundle ID 固定）
- 如遇签名错误 / "已损坏"提示，运行 `rebuild` 修复
- 启动前脚本会自动检查副本数据目录：
  - 普通目录 → 放行
  - 软链接且目标可达（外置盘已挂载）→ 放行
  - 软链接但目标不可达（外置盘未挂载）→ **拒绝启动**
- 不要修改副本名：名字决定 Bundle ID 和容器路径，改名会导致新容器、旧数据变孤儿
- 迁移到外置盘：见独立项目 [wechat-data-migrate](https://github.com/Journey17/wechat-data-migrate)