# 把微信副本数据迁移到外置磁盘（软链接方案）

适用场景：微信多开副本的数据在本地磁盘占用过大，希望放到外置 APFS 卷，同时保持 `rebuild`、聊记录、登录态均不受影响。

原理：不修改 App、不修改容器配置，只把容器内的 `Data/Documents` 替换为指向外置盘的软链接。微信对此完全透明。

## 前提

- 外置盘已格式化为 **APFS**（推荐，保留完整元数据）
- 外置盘剩余空间大于副本数据量
- 知道要迁移的副本 Bundle ID：

```bash
APP="小微信1.app"                # 你的副本名
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "/Applications/$APP/Contents/Info.plist")
echo "$BUNDLE_ID"                # 形如 com.tencent.xinWeChat.dual.xxxxxxxx
```

## 步骤

### 0. 设置变量

```bash
APP="小微信1.app"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "/Applications/$APP/Contents/Info.plist")
DATA="$HOME/Library/Containers/$BUNDLE_ID/Data"
DISK="/Volumes/YourDisk"                       # ← 改成你的外置卷挂载点
TARGET="$DISK/WeChatData/$APP"                 # 外置盘上的存放位置
```

### 1. 完全退出副本

```bash
pkill -f "/Applications/$APP"
# macOS 自带的 pgrep 不支持 -c
ps aux | grep "[小]微信" | wc -l    # 确认无残留
```

### 2. 复制数据（用 ditto，不要用 rsync）

```bash
mkdir -p "$TARGET"
caffeinate -dimsu ditto "$DATA/Documents" "$TARGET/Documents"
```

- `ditto` 会完整保留权限位、扩展属性、资源分支
- macOS 自带的 `rsync`（openrsync）处理大量小文件时可能产生 AppleDouble 垃圾或误报，不推荐
- `caffeinate` 防止复制过程中系统睡眠

### 3. 三层校验

```bash
# ① 路径集合 + 文件数量
diff <(cd "$DATA/Documents" && find . | sort) \
     <(cd "$TARGET/Documents" && find . | sort) && echo "路径集合一致"

find "$DATA/Documents" -type f | wc -l
find "$TARGET/Documents" -type f | wc -l

# ② 字节数
du -sk "$DATA/Documents" "$TARGET/Documents"

# ③ 关键文件 SHA-256（数据库等）
cd "$TARGET/Documents"
find . -name "*.db" -type f -exec shasum -a 256 {} \; | shasum -a 256
# 对源目录执行同一条命令，对比结果
```

### 4. 切换为软链接（原目录改名留底）

```bash
mv "$DATA/Documents" "$DATA/Documents_backup_$(date +%Y%m%d)"
ln -s "$TARGET/Documents" "$DATA/Documents"
ls -l "$DATA/Documents"     # 应显示 -> $TARGET/Documents
```

### 5. 启动验证

```bash
open -n "/Applications/$APP"
sleep 10

# 确认微信实际读的是外置盘
PID=$(pgrep -f "$APP/Contents/MacOS/WeChat" | head -1)
lsof -p "$PID" | grep "$DISK" | head -5
```

再用微信本身验证：收发消息、打开历史聊天、点开老图片、发一个文件。

### 6. 观察后删除备份

运行 3–7 天确认一切正常后：

```bash
rm -rf "$DATA/Documents_backup_*"
```

删除后用 `df -h` 确认内置盘已释放空间。

## 回滚

```bash
pkill -f "/Applications/$APP"

# 先确认 Documents 仍是软链接（输出以 l 开头），再删除
ls -l "$DATA/Documents"
rm "$DATA/Documents"                    # 只删软链接本身，不要加 -rf

# 方案 A：用本地备份
mv "$DATA/Documents_backup_"* "$DATA/Documents"

# 方案 B：备份已删除时，从外置盘复制回来
caffeinate -dimsu ditto "$TARGET/Documents" "$DATA/Documents"
```

回滚前必须退出微信，否则会得到不一致的数据库。

## 为什么 `rebuild` 不影响软链接

本项目的 Bundle ID 由副本名 hash 固定生成。`rebuild` 只会：删除 App → 从主微信重新复制 → 写入**同一个** Bundle ID → 重签。

容器路径 `~/Library/Containers/<Bundle ID>/` 因此保持不变，容器内的软链接不被触碰。

## 注意事项

- **外置盘未挂载时不要启动副本**：软链接断链，微信可能启动失败或功能异常。`wechat-multi.sh start/auto/multi` 已内置检查（断链拒绝启动），但直接点 App 图标会绕过检查
- 外置盘上的图片、视频、文件缓存是**明文**；数据库本身由微信加密。请妥善保管移动硬盘
- 建议为外置盘配置独立备份（Time Machine 或定期复制到第二块盘）
- 如果修改副本名，Bundle ID 会变，需要重新执行本迁移流程