# certbot-nginx scripts (alias: ng)

This folder stores two Bash scripts for issuing and managing Let’s Encrypt certificates via certbot + nginx.

Install on server (as root):

```bash
install -m 755 scripts/ng/certbot_nginx_issue.sh /usr/local/bin/certbot_nginx_issue.sh
install -m 755 scripts/ng/ng_manage.sh /usr/local/bin/ng_manage.sh
ln -sf /usr/local/bin/ng_manage.sh /usr/local/bin/ng
```

Usage examples:

```bash
# Issue/renew with redirect in production
EMAIL="admin@example.com" DOMAINS="example.com,www.example.com" certbot_nginx_issue.sh

# Staging test
EMAIL="admin@example.com" DOMAINS="example.com" certbot_nginx_issue.sh --staging

# Open TUI menu
ng
```

Notes:
- Run as root.
- certbot-nginx cannot request wildcard certs; use DNS plugin instead for *.domain.
- Ensure nginx is installed and reachable on 80/443 during issuance.
