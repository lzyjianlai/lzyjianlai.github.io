#!/usr/bin/env bash
set -euo pipefail

# Default options
EMAIL="${EMAIL:-}"
DOMAINS="${DOMAINS:-}"
REDIRECT="${REDIRECT:-true}"     # true/false
STAGING="${STAGING:-false}"      # true/false
EAB_KID="${EAB_KID:-}"
EAB_HMAC_KEY="${EAB_HMAC_KEY:-}"

print_help() {
  cat <<EOF
Usage:
  EMAIL="you@example.com" DOMAINS="example.com,www.example.com" certbot_nginx_issue.sh [--no-redirect] [--staging]
Options:
  EMAIL       证书邮箱（必填）
  DOMAINS     逗号分隔的域名列表（必填），例如：example.com,www.example.com
  --no-redirect   不自动跳转到 HTTPS
  --staging       使用 Let's Encrypt 测试环境（不计次、仅测试）
  EAB_KID / EAB_HMAC_KEY   可选，用于 ACME 运营商需要 EAB 的场景（多数情况留空）
示例：
  EMAIL="admin@ex.com" DOMAINS="ex.com,www.ex.com" ./certbot_nginx_issue.sh
EOF
}

# Parse flags
for arg in "$@"; do
  case "$arg" in
    --no-redirect) REDIRECT="false";;
    --staging) STAGING="true";;
    -h|--help) print_help; exit 0;;
    *) echo "未知参数: $arg"; print_help; exit 2;;
  esac
done

require_root() {
  if [[ $EUID -ne 0 ]]; then
    echo "请以 root 身份运行。"
    exit 1
  fi
}

detect_os() {
  if [[ -f /etc/os-release ]]; then
    . /etc/os-release
    OS_ID="${ID:-}"
    OS_VER_ID="${VERSION_ID:-}"
  else
    OS_ID=""
    OS_VER_ID=""
  fi
}

install_certbot_nginx() {
  # Prefer snap if available (官方推荐)
  if command -v snap >/dev/null 2>&1; then
    if ! snap list | grep -q "^core"; then
      snap install core
    fi
    if ! snap list | grep -q "^certbot"; then
      snap install --classic certbot
    fi
    if ! command -v certbot >/dev/null 2>&1; then
      ln -sf /snap/bin/certbot /usr/bin/certbot
    fi
  else
    # Fallback by distro
    case "$OS_ID" in
      ubuntu|debian)
        apt-get update
        apt-get install -y certbot python3-certbot-nginx
        ;;
      centos|rhel|rocky|almalinux|ol)
        if command -v dnf >/dev/null 2>&1; then
          dnf install -y epel-release || true
          dnf install -y certbot python3-certbot-nginx
        else
          yum install -y epel-release || true
          yum install -y certbot python3-certbot-nginx
        fi
        ;;
      fedora)
        dnf install -y certbot python3-certbot-nginx
        ;;
      *)
        echo "未能识别系统，尝试通用方式安装 certbot 失败。请手动安装 certbot 与 certbot-nginx。"
        exit 1
        ;;
    esac
  fi

  if ! nginx -v >/dev/null 2>&1; then
    echo "未检测到 nginx，请先安装并配置好 nginx。"
    exit 1
  fi
}

open_firewall_ports() {
  # 打开 80/443
  if command -v ufw >/dev/null 2>&1; then
    ufw allow 80/tcp || true
    ufw allow 443/tcp || true
  fi
  if command -v firewall-cmd >/dev/null 2>&1; then
    firewall-cmd --permanent --add-service=http || true
    firewall-cmd --permanent --add-service=https || true
    firewall-cmd --reload || true
  fi
}

ensure_nginx_running() {
  if systemctl is-enabled nginx >/dev/null 2>&1 || systemctl status nginx >/dev/null 2>&1; then
    systemctl start nginx || true
    systemctl enable nginx || true
  fi
}

issue_cert() {
  local args=(--agree-tos -n --nginx)
  if [[ -z "$EMAIL" || -z "$DOMAINS" ]]; then
    echo "EMAIL 与 DOMAINS 不能为空。"
    print_help
    exit 2
  fi
  args+=(--email "$EMAIL")

  # 处理域名
  IFS=',' read -r -a arr <<< "$DOMAINS"
  for d in "${arr[@]}"; do
    d_trim="$(echo "$d" | xargs)"
    [[ -n "$d_trim" ]] && args+=(-d "$d_trim")
  done

  if [[ "$REDIRECT" == "true" ]]; then
    args+=(--redirect)
  else
    args+=(--no-redirect)
  fi

  if [[ "$STAGING" == "true" ]]; then
    args+=(--test-cert)
  fi

  if [[ -n "${EAB_KID}" && -n "${EAB_HMAC_KEY}" ]]; then
    args+=(--eab-kid "$EAB_KID" --eab-hmac-key "$EAB_HMAC_KEY")
  fi

  echo "执行：certbot ${args[*]}"
  certbot "${args[@]}"
}

post_info() {
  echo "完成。常用命令："
  echo "  查看证书：certbot certificates"
  echo "  续期测试：certbot renew --dry-run"
  echo "  手动续期：certbot renew"
  echo "nginx 配置测试与重载："
  echo "  nginx -t && systemctl reload nginx"
}

main() {
  require_root
  detect_os
  install_certbot_nginx
  open_firewall_ports
  ensure_nginx_running
  issue_cert
  post_info
}

main "$@"
