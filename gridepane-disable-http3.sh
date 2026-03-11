cat >/usr/local/bin/vm6-disable-http3-gridpane.sh <<'SCRIPT'
#!/usr/bin/env bash
set -Eeuo pipefail

APP_NAME="VM6 Networks Ltd - GridPane HTTP/3 Disable Tool"
VERSION="1.0.0"

BACKUP_ROOT="/root/vm6-http3-backups"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$BACKUP_ROOT/$TIMESTAMP"

CHANGED_FILES=()
PROCESSED_DOMAINS=()
FAILED_DOMAINS=()

RED=$'\033[0;31m'
GREEN=$'\033[0;32m'
YELLOW=$'\033[1;33m'
BLUE=$'\033[0;34m'
NC=$'\033[0m'

print_header() {
  echo
  echo "============================================================"
  echo " $APP_NAME"
  echo " Version: $VERSION"
  echo "============================================================"
  echo
}

info()    { echo "${BLUE}[INFO]${NC} $*"; }
warn()    { echo "${YELLOW}[WARN]${NC} $*"; }
success() { echo "${GREEN}[ OK ]${NC} $*"; }
error()   { echo "${RED}[FAIL]${NC} $*" >&2; }

usage() {
  cat <<EOF
Usage:
  $(basename "$0") --domain example.com [--domain example2.com]
  $(basename "$0") --all
  $(basename "$0") --list
  $(basename "$0") --help

Options:
  --domain DOMAIN   Disable HTTP/3 for a specific domain (can be repeated)
  --all             Disable HTTP/3 for all detected GridPane domains
  --list            List detected GridPane domains
  --help            Show this help

What this script does:
  - Backs up any file it edits
  - Comments out active QUIC / HTTP/3 directives
  - Comments out Alt-Svc advertisement headers
  - Tests nginx config before reload
  - Reloads nginx if config is valid
  - Verifies Alt-Svc response header per domain

Files checked per domain:
  /etc/nginx/sites-available/<domain>
  /etc/nginx/common/<domain>-static.conf
  /etc/nginx/common/<domain>-wpcommon.conf
  /etc/nginx/common/<domain>-wp-redis.conf
  /etc/nginx/common/<domain>-sitemap.conf
  /etc/nginx/common/<domain>-php.conf
EOF
}

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    error "Please run this script as root."
    exit 1
  fi
}

require_gridpane_layout() {
  if [[ ! -d /etc/nginx/sites-available ]] || [[ ! -d /etc/nginx/common ]]; then
    error "This does not look like a supported GridPane nginx layout."
    exit 1
  fi
}

backup_file() {
  local file="$1"
  [[ -f "$file" ]] || return 0

  mkdir -p "$BACKUP_DIR$(dirname "$file")"
  cp -a "$file" "$BACKUP_DIR$file"

  if [[ ! " ${CHANGED_FILES[*]} " =~ " $file " ]]; then
    CHANGED_FILES+=("$file")
  fi
}

comment_http3_lines() {
  local file="$1"
  [[ -f "$file" ]] || return 0

  backup_file "$file"

  perl -0pi -e '
    s{^(\s*)(listen\s+\[::\]:443\s+quic;)}{$1# $2}mg;
    s{^(\s*)(listen\s+443\s+quic;)}{$1# $2}mg;
    s{^(\s*)(http3\s+on;)}{$1# $2}mg;
    s{^(\s*)(quic_retry\s+on;)}{$1# $2}mg;
    s{^(\s*)(quic_gso\s+on;)}{$1# $2}mg;
    s{^(\s*)(more_set_headers\s+'\''Alt-Svc h3=":443"; ma=86400'\'';)}{$1# $2}mg;
  ' "$file"
}

restore_backups() {
  if [[ ! -d "$BACKUP_DIR" ]]; then
    error "No backup directory exists for this run."
    exit 1
  fi

  info "Restoring backups from $BACKUP_DIR"

  (
    cd "$BACKUP_DIR" || exit 1
    find . -type f | while read -r relfile; do
      src="$BACKUP_DIR/$relfile"
      dst="/$relfile"
      cp -a "$src" "$dst"
      echo "Restored $dst"
    done
  )

  nginx -t
  if command -v gp >/dev/null 2>&1; then
    gp ngx reload
  else
    systemctl reload nginx
  fi
}

is_real_domain() {
  local name="$1"

  [[ "$name" == *.* ]] || return 1
  [[ "$name" == *.gridpanevps.com ]] && return 1
  [[ "$name" == *stat.gridpanevps.com ]] && return 1
  [[ "$name" == "default" ]] && return 1

  return 0
}

list_domains() {
  local domains=()
  local file
  shopt -s nullglob
  for file in /etc/nginx/sites-available/*; do
    local name
    name="$(basename "$file")"
    if is_real_domain "$name"; then
      domains+=("$name")
    fi
  done
  shopt -u nullglob

  if [[ ${#domains[@]} -eq 0 ]]; then
    warn "No GridPane domains detected."
    return 0
  fi

  printf '%s\n' "${domains[@]}" | sort -u
}

process_domain() {
  local domain="$1"

  if ! is_real_domain "$domain"; then
    warn "Skipping non-site entry: $domain"
    return 0
  fi

  if [[ ! -f "/etc/nginx/sites-available/$domain" ]]; then
    warn "Skipping $domain - vhost file not found."
    FAILED_DOMAINS+=("$domain")
    return 0
  fi

  info "Processing $domain"

  local files=(
    "/etc/nginx/sites-available/$domain"
    "/etc/nginx/common/$domain-static.conf"
    "/etc/nginx/common/$domain-wpcommon.conf"
    "/etc/nginx/common/$domain-wp-redis.conf"
    "/etc/nginx/common/$domain-sitemap.conf"
    "/etc/nginx/common/$domain-php.conf"
  )

  local f
  for f in "${files[@]}"; do
    comment_http3_lines "$f"
  done

  PROCESSED_DOMAINS+=("$domain")
}

verify_domain() {
  local domain="$1"

  echo "----- $domain -----"
  if curl -kIsS --max-time 15 "https://$domain" | grep -i '^alt-svc:'; then
    warn "Alt-Svc still present on $domain"
    return 1
  else
    success "No Alt-Svc header on $domain"
    return 0
  fi
}

reload_nginx() {
  info "Testing nginx configuration..."
  nginx -t

  info "Reloading nginx..."
  if command -v gp >/dev/null 2>&1; then
    gp ngx reload
  else
    systemctl reload nginx
  fi

  success "Nginx reloaded successfully."
}

main() {
  require_root
  require_gridpane_layout
  mkdir -p "$BACKUP_ROOT"

  local mode=""
  local -a domains=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --domain)
        shift
        [[ $# -gt 0 ]] || { error "--domain requires a value"; exit 1; }
        domains+=("$1")
        mode="domain"
        ;;
      --all)
        mode="all"
        ;;
      --list)
        list_domains
        exit 0
        ;;
      --help|-h)
        usage
        exit 0
        ;;
      *)
        error "Unknown argument: $1"
        usage
        exit 1
        ;;
    esac
    shift
  done

  print_header

  if [[ -z "$mode" ]]; then
    usage
    exit 1
  fi

  if [[ "$mode" == "all" ]]; then
    mapfile -t domains < <(list_domains)
  fi

  if [[ ${#domains[@]} -eq 0 ]]; then
    error "No domains to process."
    exit 1
  fi

  info "Backup directory: $BACKUP_DIR"
  echo

  local domain
  for domain in "${domains[@]}"; do
    process_domain "$domain"
  done

  if [[ ${#PROCESSED_DOMAINS[@]} -eq 0 ]]; then
    warn "No domains were processed."
    exit 1
  fi

  echo
  reload_nginx
  echo

  info "Verification results:"
  local verify_fail=0
  for domain in "${PROCESSED_DOMAINS[@]}"; do
    verify_domain "$domain" || verify_fail=1
  done

  echo
  echo "============================================================"
  success "Completed."
  echo "Backup directory: $BACKUP_DIR"
  echo "Processed domains: ${PROCESSED_DOMAINS[*]}"
  if [[ ${#FAILED_DOMAINS[@]} -gt 0 ]]; then
    echo "Skipped/failed domains: ${FAILED_DOMAINS[*]}"
  fi
  if [[ $verify_fail -ne 0 ]]; then
    warn "Some domains still advertise Alt-Svc. Review site-specific custom includes."
  fi
  echo "============================================================"
  echo
}

main "$@"
SCRIPT

chmod +x /usr/local/bin/vm6-disable-http3-gridpane.sh
echo "Installed: /usr/local/bin/vm6-disable-http3-gridpane.sh"
