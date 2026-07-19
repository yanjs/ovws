#!/bin/bash
set -euo pipefail

OVWS="${OVWS:-ovws}"  # 命令名，通过环境变量可更换
INSTALL_DIR="${INSTALL_DIR:-$HOME/.local}"
BIN_DIR="$INSTALL_DIR/bin"
SHARE_DIR="$INSTALL_DIR/share/$OVWS"

# --- 依赖检查 ---

check_dep() {
    if ! command -v "$1" &>/dev/null; then
        echo "Error: '$1' not found, please install it first."
        exit 1
    fi
}

check_dep python3
check_dep rsync

if ! grep -q overlay /proc/filesystems 2>/dev/null; then
    echo "Warning: overlayfs not found in /proc/filesystems, 'modprobe overlay' may be needed."
fi

# --- 安装 ---

# 检测脚本自身所在目录（支持通过符号链接执行）
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"

# 已经在目标位置
if [ "$SCRIPT_DIR" = "$SHARE_DIR" ]; then
    echo "Already installed at $SHARE_DIR"
else
    echo "Installing $OVWS to $SHARE_DIR ..."
    mkdir -p "$(dirname "$SHARE_DIR")"
    # 如果目标已存在，先备份
    [ -d "$SHARE_DIR" ] && mv "$SHARE_DIR" "${SHARE_DIR}.bak.$(date +%s)"
    rsync -a --exclude=.git "$SCRIPT_DIR/" "$SHARE_DIR/"
fi

# 创建符号链接
mkdir -p "$BIN_DIR"
if [ -f "$BIN_DIR/$OVWS" ] || [ -L "$BIN_DIR/$OVWS" ]; then
    echo "Warning: $BIN_DIR/$OVWS already exists, skipping symlink"
else
    ln -s "$SHARE_DIR/$OVWS" "$BIN_DIR/$OVWS"
    echo "Created symlink: $BIN_DIR/$OVWS → $SHARE_DIR/$OVWS"
fi

# 检查 PATH
if ! echo "$PATH" | tr ':' '\n' | grep -qx "$BIN_DIR"; then
    echo ""
    echo "Warning: $BIN_DIR is not in PATH."
    echo "Add this line to your ~/.bashrc:"
    echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
fi

echo ""
echo "$OVWS installed. Run '$OVWS version' to verify."
