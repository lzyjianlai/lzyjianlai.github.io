#!/usr/bin/env bash
set -euo pipefail

TITLE="Nginx & Certbot 管理"
HEIGHT=20
WIDTH=70
MENU_HEIGHT=12

has_whiptail() { command -v whiptail >/dev/null 2>&1; }
msg() { if has_whiptail; then whiptail --title "$TITLE" --msgbox "$1" 12 70; else echo -e "$1"; read -rp "回车继续..."; fi; }
ask_input() {
  local prompt="$1" default="${2:-}"
  if has_whiptail; then
    whiptail --title "$TITLE" --inputbox "$prompt" 10 70 "$default" 3>&1 1>&2 2>&3
  else
    read -rp "$prompt [默认: $default]: " val; echo "${val:-$default}"
  fi
}
ask_yesno() {
  local prompt="$1" default="${2:-yes}" # yes/no
  if has_whiptail; then
    if whiptail --title "$TITLE" --yesno "$prompt" 10 70; then echo "yes"; else echo "no"; fi
  else
    read -rp "$prompt (y/N): " yn; [[ "${yn,,}" == y* ]] && echo "yes" || echo "no"
  fi
}
menu() {
  if has_whiptail; then
    whiptail --title "$TITLE" --menu "选择操作" $HEIGHT $WIDTH $MENU_HEIGHT \
      1 "签发/更新证书（certbot-nginx）" \
      2 "查看所有证书与到期" \
      3 "续期（全部）" \
      4 "测试续期（dry-run）" \
      5 "删除/吊销证书" \
      6 "检测 Nginx 配置并重载" \
      7 "查看 certbot 日志" \
      8 "管理 auto-renew（systemd timer）" \
      9 "列出 nginx server_name" \
      0 "退出" 3>&1 1>&2 2>&3
  else
    echo "1) 签发/更新证书（certbot-nginx）"
    echo "2) 查看所有证书与到期"
    echo "3) 续期（全部）"
    echo "4) 测试续期（dry-run）"
    echo "5) 删除/吊销证书"
    echo "6) 检测 Nginx 配置并重载"
    echo "7) 查看 certbot 日志"
    echo "8) 管理 auto-renew（systemd timer）"
    echo "9) 列出 nginx server_name"
    echo "0) 退出"
    read -rp "选择: " choice; echo "$choice"
  fi
}

require_root() {
  if [[ $EUID -ne 0 ]]; then
    msg "请以 root 身份运行。"
    exit 1
  fi
}

issue_or_update() {
  local email domains redirect staging
  email="$(ask_input '输入邮箱（Let's Encrypt 通知）：' '')"
  domains="$(ask_input '输入域名（逗号分隔）：' '')"
  [[ -z "$email" || -z "$domains" ]] && { msg "邮箱与域名均不能为空"; return; }
  redirect="$(ask_yesno '是否自动跳转到 HTTPS？')"
  staging="$(ask_yesno '是否使用测试环境（staging）？')"

  local REDIRECT="true"; [[ "$redirect" == "no" ]] && REDIRECT="false"
  local STAGING="false"; [[ "$staging" == "yes" ]] && STAGING="true"

  EMAIL="$email" DOMAINS="$domains" REDIRECT="$REDIRECT" STAGING="$STAGING" certbot_nginx_issue.sh || {
    msg "执行失败，请检查上方输出与日志。"
    return
  }
  msg "已完成签发/更新。"
}

list_certs() {
  certbot certificates || true
  msg "已显示证书列表。"
}

renew_all() {
  certbot renew || true
  msg "续期命令已执行。"
}

dry_run() {
  certbot renew --dry-run || true
  msg "dry-run 已执行。"
}

delete_revoke() {
  local name
  name="$(ask_input '输入要删除/吊销的主证书名称（如 example.com）：' '')"
  [[ -z "$name" ]] && { msg "证书名称不能为空"; return; }
  if [[ "$(ask_yesno "确认删除/吊销 $name ?")" == "yes" ]]; then
    certbot delete --cert-name "$name" || true
    msg "删除/吊销命令已执行。"
  fi
}

nginx_reload() {
  if nginx -t; then
    systemctl reload nginx || true
    msg "配置测试通过，已重载 nginx。"
  else
    msg "配置测试失败，请修复 nginx 配置。"
  fi
}

view_logs() {
  local log="/var/log/letsencrypt/letsencrypt.log"
  if [[ -f "$log" ]]; then
    if has_whiptail; then
      whiptail --title "$TITLE - certbot log (tail -200)" --scrolltext --msgbox "$(tail -n 200 "$log")" 25 90
    else
      tail -n 200 "$log" || true
      read -rp "回车继续..."
    fi
  else
    msg "未找到日志：$log"
  fi
}

manage_timer() {
  local status; status="$(systemctl is-enabled certbot.timer 2>/dev/null || echo "disabled")"
  local active; active="$(systemctl is-active certbot.timer 2>/dev/null || echo "inactive")"
  local info="当前 status: $status, active: $active
启用：systemctl enable --now certbot.timer
停用：systemctl disable --now certbot.timer"
  if [[ "$(ask_yesno "$info\n\n是否切换启停状态？")" == "yes" ]]; then
    if systemctl is-active certbot.timer >/dev/null 2>&1; then
      systemctl disable --now certbot.timer || true
      msg "已停用 certbot.timer"
    else
      systemctl enable --now certbot.timer || true
      msg "已启用 certbot.timer"
    fi
  fi
}

list_nginx_server_names() {
  echo "扫描 /etc/nginx 下的 server_name："
  grep -Rni --include="*.conf" "server_name" /etc/nginx 2>/dev/null || true
  msg "已列出可能的 server_name。"
}

main() {
  require_root
  while true; do
    choice="$(menu || true)"
    case "$choice" in
      1) issue_or_update ;;
      2) list_certs ;;
      3) renew_all ;;
      4) dry_run ;;
      5) delete_revoke ;;
      6) nginx_reload ;;
      7) view_logs ;;
      8) manage_timer ;;
      9) list_nginx_server_names ;;
      0|"") exit 0 ;;
      *) msg "无效选择";;
    esac
  done
}

main "$@"
