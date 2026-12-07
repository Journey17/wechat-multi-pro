#!/bin/bash
# macOS WeChat Multi Instance Script (Pro)
# Usage:
#   sudo ./wechat-multi.sh auto --force
#   sudo ./wechat-multi.sh multi 3 --force   # 多开3个副本
#   sudo ./wechat-multi.sh rebuild --force   # 更新后自动重建所有副本

set -euo pipefail

# 颜色
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'

# 默认路径
WECHAT_APP="/Applications/WeChat.app"
DEST_DIR="/Applications"
BASE_APP_NAME="小微信"
FORCE=0

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || { echo -e "${RED}缺少命令: $1${NC}"; exit 1; }
}
for cmd in ditto codesign xattr /usr/libexec/PlistBuddy; do require_cmd "$cmd"; done

check_wechat() {
    if [ ! -d "$WECHAT_APP" ]; then
        echo -e "${RED}未找到微信: $WECHAT_APP${NC}"
        exit 1
    fi
    echo -e "${GREEN}✓ 检测到微信已安装${NC}"
}

remove_app() {
    local dest="$DEST_DIR/$1"
    if [ -d "$dest" ]; then
        if [ $FORCE -eq 1 ]; then
            sudo rm -rf "$dest"
        else
            read -r -p "是否删除并重新创建 $1? (y/n): " yn
            if [[ $yn =~ ^[Yy]$ ]]; then
                sudo rm -rf "$dest"
            else
                echo -e "${YELLOW}已取消重建 $1${NC}"
                return 1
            fi
        fi
    fi
}

copy_wechat() {
    local app_name=$1
    sudo ditto "$WECHAT_APP" "$DEST_DIR/$app_name"
}

modify_bundle_id() {
    local app_name=$1
    local info_plist="$DEST_DIR/$app_name/Contents/Info.plist"
    # 固定 ID：由副本名生成 hash，重建/更新后 ID 不变，容器不再产生孤儿
    local new_id="com.tencent.xinWeChat.dual.$(printf %s "$app_name" | md5 -q | cut -c1-8)"
    sudo /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $new_id" "$info_plist"
    sudo /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $app_name" "$info_plist" || true
}

resign_app() {
    local app_name=$1
    local dest="$DEST_DIR/$app_name"
    sudo rm -rf "$dest/Contents/_CodeSignature" || true
    sudo xattr -dr com.apple.quarantine "$dest" || true
    sudo codesign --force --deep --sign - --timestamp=none "$dest"
}

# 获取真实用户家目录（避免 sudo 重置 HOME 到 /var/root 导致断链拦截失效）
get_real_home() {
    if [ -n "${SUDO_USER:-}" ]; then
        dscl . -read "/Users/$SUDO_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}'
    else
        printf '%s\n' "$HOME"
    fi
}

# 通用数据目录检查：不依赖外置盘路径，只看副本自己的容器状态
# 只拦截危险情况：Documents 是软链接但目标不可达（外置盘未挂载）
check_data_dir() {
    local app_name=$1
    local info_plist="$DEST_DIR/$app_name/Contents/Info.plist"
    [ -f "$info_plist" ] || return 0

    local container_id
    container_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$info_plist" 2>/dev/null) || return 0
    local real_home
    real_home=$(get_real_home)
    local container="$real_home/Library/Containers/$container_id"
    local data_dir="$container/Data/Documents"

    # 容器尚未建立（首次运行）→ 放行
    [ -d "$container" ] || return 0

    # 软链接断链 = 外置盘不在 → 拒绝
    if [ -L "$data_dir" ] && [ ! -e "$data_dir" ]; then
        echo -e "${RED}✗ $app_name 的数据目录不可达（外置盘未挂载？）${NC}"
        echo -e "   $data_dir -> $(readlink "$data_dir")"
        return 1
    fi
    return 0
}

start_apps() {
    # 修复：删除原版开头的 shift，它会吞掉第一个参数
    # （导致 start/auto 不启动主微信、multi N 只启动 N-1 个副本）
    for app_name in "$@"; do
        check_data_dir "$app_name" || { echo -e "${YELLOW}跳过 $app_name${NC}"; continue; }
        if [[ "$app_name" == "WeChat.app" ]]; then
            open "$DEST_DIR/$app_name"      # 主微信：已运行则仅激活，避免双开
        else
            open -n "$DEST_DIR/$app_name"   # 副本：强制新实例
        fi
        sleep 1
    done
}

kill_wechat() {
    pkill -f "WeChat" || true
}

# 查找已存在的小微信副本
list_existing_apps() {
    ls "$DEST_DIR" | grep "^$BASE_APP_NAME[0-9]*\.app$" || true
}

main() {
    case "${1:-}" in
        setup)
            check_wechat
            remove_app "${BASE_APP_NAME}.app" || exit 0
            copy_wechat "${BASE_APP_NAME}.app"
            modify_bundle_id "${BASE_APP_NAME}.app"
            resign_app "${BASE_APP_NAME}.app"
            ;;
        start)
            check_wechat
            start_apps "WeChat.app" "${BASE_APP_NAME}.app"
            ;;
        auto)
            check_wechat
            remove_app "${BASE_APP_NAME}.app" || exit 0
            copy_wechat "${BASE_APP_NAME}.app"
            modify_bundle_id "${BASE_APP_NAME}.app"
            resign_app "${BASE_APP_NAME}.app"
            start_apps "WeChat.app" "${BASE_APP_NAME}.app"
            ;;
        multi)
            local count=${2:-2}
            if ! [[ "$count" =~ ^[1-9][0-9]*$ ]]; then
                echo -e "${RED}multi 参数必须为正整数，收到: $count${NC}"
                exit 1
            fi
            check_wechat
            for i in $(seq 1 "$count"); do
                local app_name="${BASE_APP_NAME}${i}.app"
                remove_app "$app_name" || continue
                copy_wechat "$app_name"
                modify_bundle_id "$app_name"
                resign_app "$app_name"
            done
            start_apps $(for i in $(seq 1 "$count"); do echo "${BASE_APP_NAME}${i}.app"; done)
            ;;
        rebuild)
            check_wechat
            echo -e "${BLUE}检测到系统更新或微信更新，正在重建副本...${NC}"
            local apps=$(list_existing_apps)
            for app_name in $apps; do
                echo -e "${YELLOW}重建 $app_name ...${NC}"
                remove_app "$app_name" || continue
                copy_wechat "$app_name"
                modify_bundle_id "$app_name"
                resign_app "$app_name"
            done
            echo -e "${GREEN}✓ 所有副本已重新生成${NC}"
            ;;
        -k|kill)
            kill_wechat
            ;;
        -h|--help|"")
            echo "用法: $0 {setup|start|auto|multi N|rebuild|kill} [--force]"
            ;;
        *)
            echo -e "${RED}未知参数: $1${NC}"
            exit 1
            ;;
    esac
}

# 提取 --force 并从参数中移除，避免它出现在首位时被当成未知子命令
ARGS=()
for arg in "$@"; do
    if [[ $arg == "--force" ]]; then FORCE=1; else ARGS+=("$arg"); fi
done
main "${ARGS[@]:-}"
