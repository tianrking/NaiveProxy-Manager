#!/bin/bash
# ==============================================================================
# NaiveProxy Manager Script (naiveproxy_manager.sh)
# 
# Description:
#   A comprehensive tool to Install, Manage, and Configure a NaiveProxy server.
#   Designed to provide an "All-in-One" solution similar to AnyTLS-Go-Script.
#
# Features:
#   - One-Click Install/Update
#   - Interactive Menu Interface
#   - Automated Dependency Handling
#   - Smart Port Conflict Resolution
#   - Systemd Service Management (Start/Stop/Restart/Log)
#   - QR Code Generation for Mobile Clients
#   - China Network Optimization (GoProxy)
#
# Usage:
#   sudo ./naiveproxy_manager.sh [install|start|stop|restart|status|log|qr|uninstall|help]
#   OR just run without arguments for the Interactive Menu.
#
# Author: Antigravity Agent
# Version: 1.0.0
# ==============================================================================

set -e

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# --- Globals ---
GO_VERSION="1.23.0"
CADDY_BIN="/usr/local/bin/caddy"
CADDY_FILE="/etc/caddy/Caddyfile"
WEB_ROOT="/var/www/html"
SERVICE_NAME="caddy"

# --- Helpers ---
log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }
log_header() { echo -e "\n${BLUE}=== $1 ===${NC}"; }

check_root() {
    if [ "$EUID" -ne 0 ]; then
        log_error "Please run as root (sudo ./naiveproxy_manager.sh)"
    fi
}

check_dependencies() {
    log_info "Checking system dependencies..."
    apt-get update -qq || true
    apt-get install -y curl git libnss3-tools tar qrencode lsof net-tools || true
}

# --- Core Logic: Install ---
install_naive() {
    log_header "Installing NaiveProxy Server"
    
    # 1. Proxy Setup
    echo -e "Network Environment Selection:"
    echo -e " [1] Global (Direct)"
    echo -e " [2] China Mainland (Use GoProxy+Mirrors)"
    read -p "Select [1]: " NET_CHOICE
    if [ "$NET_CHOICE" == "2" ]; then
        export GOPROXY="https://goproxy.cn,direct"
        log_info "Enabled China network optimizations."
    fi

    check_dependencies
    
    # 2. Config Input
    read -p "Domain (e.g., example.com): " DOMAIN
    read -p "Email (for SSL): " EMAIL
    read -p "Proxy Username: " PROXY_USER
    read -p "Proxy Password: " PROXY_PASS
    
    [ -z "$DOMAIN" ] && log_error "Domain required!"
    
    # 3. Go Install
    if ! command -v go &> /dev/null; then
        log_info "Installing Go $GO_VERSION..."
        ARCH=$(dpkg --print-architecture)
        if [ "$ARCH" = "amd64" ]; then GO_ARCH="amd64"; 
        elif [ "$ARCH" = "arm64" ]; then GO_ARCH="arm64";
        else log_error "Unsupported arch: $ARCH"; fi
        
        wget "https://go.dev/dl/go${GO_VERSION}.linux-${GO_ARCH}.tar.gz" -O go.tar.gz
        rm -rf /usr/local/go
        tar -C /usr/local -xzf go.tar.gz
        rm go.tar.gz
        
        export PATH=$PATH:/usr/local/go/bin
        if ! grep -q "/usr/local/go/bin" ~/.profile; then
            echo 'export PATH=$PATH:/usr/local/go/bin' >> ~/.profile
        fi
    else
        export PATH=$PATH:/usr/local/go/bin
    fi
    
    # 4. Build Caddy
    log_info "Building Caddy (this may take a while)..."
    go install github.com/caddyserver/xcaddy/cmd/xcaddy@latest
    ~/go/bin/xcaddy build --with github.com/caddyserver/forwardproxy=github.com/klzgrad/forwardproxy@naive
    
    mv caddy "$CADDY_BIN"
    setcap cap_net_bind_service=+ep "$CADDY_BIN"
    
    # 5. Config Files
    mkdir -p /etc/caddy "$WEB_ROOT"
    if [ ! -f "$WEB_ROOT/index.html" ]; then
        echo "<h1>Welcome to nginx!</h1>" > "$WEB_ROOT/index.html"
    fi
    
    cat > "$CADDY_FILE" <<EOF
{
  order forward_proxy before file_server
}
:443, ${DOMAIN} {
  tls ${EMAIL}
  forward_proxy {
    basic_auth ${PROXY_USER} ${PROXY_PASS}
    hide_ip
    hide_via
    probe_resistance
  }
  file_server {
    root ${WEB_ROOT}
  }
}
EOF

    # 6. Service
    cat > /etc/systemd/system/caddy.service <<EOF
[Unit]
Description=Caddy
After=network.target network-online.target
Requires=network-online.target
[Service]
User=root
Group=root
ExecStart=${CADDY_BIN} run --environ --config ${CADDY_FILE}
ExecReload=${CADDY_BIN} reload --config ${CADDY_FILE}
TimeoutStopSec=5s
LimitNOFILE=1048576
LimitNPROC=512
PrivateTmp=true
ProtectSystem=full
AmbientCapabilities=CAP_NET_BIND_SERVICE
[Install]
WantedBy=multi-user.target
EOF

    # 7. Check Ports
    log_info "Checking ports 80/443..."
    for PORT in 80 443; do
        if lsof -i :$PORT >/dev/null 2>&1; then
            PID=$(lsof -i :$PORT -t | head -n 1)
            COMM=$(ps -p $PID -o comm=)
            log_warn "Port $PORT is used by $COMM (PID $PID). Stopping it..."
            if [[ "$COMM" == "dockerd" ]]; then
                 CID=$(docker ps --format '{{.ID}}' | head -n 1) # Simplified
                 [ -n "$CID" ] && docker stop $CID
            else
                 kill -9 $PID || true
            fi
        fi
    done

    systemctl daemon-reload
    systemctl enable caddy
    systemctl restart caddy
    
    log_info "Installation Complete!"
    show_qr "$PROXY_USER" "$PROXY_PASS" "$DOMAIN"
}

# --- Core Logic: Manage ---
start_service() { systemctl start $SERVICE_NAME; log_info "Service Started"; }
stop_service() { systemctl stop $SERVICE_NAME; log_info "Service Stopped"; }
restart_service() { systemctl restart $SERVICE_NAME; log_info "Service Restarted"; }
status_service() { systemctl status $SERVICE_NAME --no-pager; }
log_service() { 
    LINES=${2:-50}
    journalctl -u $SERVICE_NAME -n "$LINES" --no-pager
}

uninstall_naive() {
    log_header "Uninstalling NaiveProxy"
    read -p "Are you sure? [y/N] " CONFIRM
    if [[ "$CONFIRM" =~ ^[Yy]$ ]]; then
        stop_service || true
        systemctl disable $SERVICE_NAME || true
        rm -f /etc/systemd/system/$SERVICE_NAME.service
        rm -f "$CADDY_BIN"
        rm -rf /etc/caddy
        systemctl daemon-reload
        log_info "Uninstalled successfully."
    else
        log_info "Cancelled."
    fi
}

extract_config() {
    if [ ! -f "$CADDY_FILE" ]; then
        log_error "Config file not found. Is it installed?"
    fi
    # Grep username/password/domain from Caddyfile is tricky if regular expressions needed.
    # For now, we ask user or store metadata. 
    # To keep script simple, we just grep the basic_auth line.
    
    # Simple extraction logic (Assumes standard format generated by this script)
    # basic_auth user pass
    AUTH_LINE=$(grep "basic_auth" "$CADDY_FILE" | awk '{$1=$1;print}')
    USER=$(echo "$AUTH_LINE" | awk '{print $2}')
    PASS=$(echo "$AUTH_LINE" | awk '{print $3}')
    
    # :443, domain {
    DOMAIN_LINE=$(grep ":443," "$CADDY_FILE")
    DOMAIN=$(echo "$DOMAIN_LINE" | awk -F', ' '{print $2}' | awk '{print $1}')
    
    show_qr "$USER" "$PASS" "$DOMAIN"
}

show_qr() {
    USER=$1
    PASS=$2
    DOMAIN=$3
    
    PROXY_URL="https://${USER}:${PASS}@${DOMAIN}"
    QUIC_URL="quic://${USER}:${PASS}@${DOMAIN}"
    
    log_header "Client Configuration"
    echo -e "Domain: $DOMAIN"
    echo -e "User:   $USER"
    echo -e "Pass:   $PASS"
    echo -e "\n${YELLOW}Config JSON:${NC}"
    echo -e "{\n  \"listen\": \"socks://127.0.0.1:1080\",\n  \"proxy\": \"$PROXY_URL\"\n}"
    
    echo -e "\n${YELLOW}Shadowrocket QR (QUIC):${NC}"
    qrencode -t ANSIUTF8 "${QUIC_URL}"
    echo -e "${CYAN}${QUIC_URL}${NC}"
}

menu() {
    clear
    echo -e "${BLUE}=========================================${NC}"
    echo -e "      NaiveProxy Manager Script V1.0      "
    echo -e "${BLUE}=========================================${NC}"
    echo -e " 1. Install / Update NaiveProxy"
    echo -e " 2. Start Service"
    echo -e " 3. Stop Service"
    echo -e " 4. Restart Service"
    echo -e " 5. Check Status"
    echo -e " 6. View Logs"
    echo -e " 7. Show Config & QR Code"
    echo -e " 8. Uninstall"
    echo -e " 0. Exit"
    echo -e "${BLUE}=========================================${NC}"
    read -p "Enter Choice [0-8]: " CHOICE
    
    case $CHOICE in
        1) install_naive ;;
        2) start_service ;;
        3) stop_service ;;
        4) restart_service ;;
        5) status_service ;;
        6) log_service ;;
        7) extract_config ;;
        8) uninstall_naive ;;
        0) exit 0 ;;
        *) log_error "Invalid choice" ;;
    esac
}

# --- Main ---
check_root

if [ $# -gt 0 ]; then
    case "$1" in
        install) install_naive ;;
        start)   start_service ;;
        stop)    stop_service ;;
        restart) restart_service ;;
        status)  status_service ;;
        log)     log_service "$@" ;; # Pass extra args like -n 100
        qr)      extract_config ;;
        uninstall) uninstall_naive ;;
        help)    echo "Usage: $0 [install|start|stop|restart|status|log|qr|uninstall]" ;;
        *)       log_error "Unknown command: $1" ;;
    esac
else
    menu
fi
