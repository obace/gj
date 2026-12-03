#!/bin/bash
set -e

# 默认 Token（请登录 https://app.traffmonetizer.io 核对是否为你本人账号的 Token）
TMTOKEN="R5Gd/5PCCp8YMgWKJTPnzm0reMHvKK4TaQx0T0fWpwg="
CONTAINER_NAME="tm"

while getopts "t:T:" opt; do
  case "$opt" in
    t|T) TMTOKEN="$OPTARG" ;;
    *) echo "用法: bash $0 [-t TOKEN]" && exit 1 ;;
  esac
done

if [ "$(id -u)" -ne 0 ]; then
  echo "请使用 root 权限运行此脚本（例如 sudo -i）"
  exit 1
fi

if [ -z "$TMTOKEN" ]; then
  echo "Token 不能为空，请前往 https://app.traffmonetizer.io 获取"
  exit 1
fi

# 识别 CPU 架构，匹配官方 cli_v2 标签
case "$(uname -m)" in
  x86_64|amd64) ARCH="latest" ;;
  aarch64|arm64) ARCH="arm64v8" ;;
  armv7l) ARCH="arm32v7" ;;
  *) echo "不支持的 CPU 架构: $(uname -m)" && exit 1 ;;
esac

# 安装基础依赖和 Docker
if ! command -v curl >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update && apt-get install -y curl
  elif command -v dnf >/dev/null 2>&1; then
    dnf install -y curl
  elif command -v yum >/dev/null 2>&1; then
    yum install -y curl
  fi
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "正在安装 Docker..."
  curl -fsSL https://get.docker.com | sh
  systemctl enable --now docker >/dev/null 2>&1 || service docker start >/dev/null 2>&1 || true
elif ! systemctl is-active docker >/dev/null 2>&1; then
  systemctl start docker >/dev/null 2>&1 || service docker start >/dev/null 2>&1 || true
fi

# 拉取最新官方镜像（确保使用已切换至 traffmonetizer.io 的版本）
echo "正在拉取最新镜像 traffmonetizer/cli_v2:${ARCH} ..."
docker pull "traffmonetizer/cli_v2:${ARCH}"

# 删除旧容器并用官方持久化卷方式重建
docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true

echo "正在启动 TraffMonetizer 容器 (${CONTAINER_NAME}) ..."
docker run -d \
  --name "$CONTAINER_NAME" \
  --restart unless-stopped \
  -e HOME=/var/lib/tm \
  -v tm-data:/var/lib/tm \
  "traffmonetizer/cli_v2:${ARCH}" \
  --token "$TMTOKEN" start accept

# 部署/更新官方推荐的 Watchtower 自动更新（仅监控 tm 容器）
docker rm -f watchtower >/dev/null 2>&1 || true
docker run -d \
  --name watchtower \
  --restart unless-stopped \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -e WATCHTOWER_CLEANUP=true \
  -e WATCHTOWER_POLL_INTERVAL=21600 \
  nickfedor/watchtower:latest \
  "$CONTAINER_NAME"

echo "部署完成！可执行以下指令检查连接状态（看到 connected 即正常）："
echo "  docker logs -f ${CONTAINER_NAME}"
