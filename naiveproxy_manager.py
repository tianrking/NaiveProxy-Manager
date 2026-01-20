#!/usr/bin/env python3
# ==============================================================================
# NaiveProxy Manager Script (Python Version)
# 
# Description:
#   Python equivalent of the naiveproxy_manager.sh script.
#   Provides specific control and error handling for NaiveProxy deployment.
#
# Requirements:
#   python3, apt (Ubuntu/Debian)
#
# Usage:
#   sudo python3 naiveproxy_manager.py [install|start|stop|restart|status|log|qr|uninstall]
#   OR run without arguments for Menu.
# ==============================================================================

import os
import sys
import shutil
import subprocess
import argparse
import time
import re

# --- Configuration ---
class Config:
    GO_VERSION = "1.23.0"
    CADDY_BIN = "/usr/local/bin/caddy"
    CADDY_FILE = "/etc/caddy/Caddyfile"
    WEB_ROOT = "/var/www/html"
    SERVICE_NAME = "caddy"

class Colors:
    HEADER = '\033[95m'
    BLUE = '\033[94m'
    GREEN = '\033[92m'
    WARNING = '\033[93m'
    FAIL = '\033[91m'
    ENDC = '\033[0m'
    BOLD = '\033[1m'

# --- Utils ---
def run_cmd(cmd, shell=False, check=True, env=None):
    try:
        final_env = os.environ.copy()
        if env: final_env.update(env)
        
        # If cmd is a list and shell=False (safe default), subprocess is happy
        # If shell=True, join list to string
        if shell and isinstance(cmd, list):
            cmd = " ".join(cmd)
            
        subprocess.run(cmd, shell=shell, check=check, env=final_env)
    except subprocess.CalledProcessError as e:
        print(f"{Colors.FAIL}Command failed: {e}{Colors.ENDC}")
        sys.exit(1)

def log_info(msg): print(f"{Colors.GREEN}[INFO]{Colors.ENDC} {msg}")
def log_warn(msg): print(f"{Colors.WARNING}[WARN]{Colors.ENDC} {msg}")
def log_error(msg): print(f"{Colors.FAIL}[ERROR]{Colors.ENDC} {msg}"); sys.exit(1)

def check_root():
    if os.geteuid() != 0:
        log_error("Must be run as root.")

# --- Actions ---
def install_naive():
    print(f"\n{Colors.HEADER}--- Install NaiveProxy ---{Colors.ENDC}")
    
    # 1. Environment
    print("Select Network Environment:")
    print(" [1] Global")
    print(" [2] China (Accelerated)")
    choice = input("Choice [1]: ").strip()
    
    go_env = {}
    if choice == "2":
        go_env["GOPROXY"] = "https://goproxy.cn,direct"
        log_info("China mirror enabled.")

    # 2. Dependencies
    log_info("Installing dependencies...")
    run_cmd(["apt-get", "update"], check=False)
    run_cmd(["apt-get", "install", "-y", "curl", "git", "libnss3-tools", "tar", "qrencode", "lsof", "net-tools"])

    # 3. Inputs
    domain = input("Domain: ").strip()
    email = input("Email: ").strip()
    user = input("Proxy User: ").strip()
    password = input("Proxy Pass: ").strip()
    if not domain: log_error("Domain required.")

    # 4. Install Go
    if not shutil.which("go"):
        log_info("Installing Go...")
        arch_map = {"x86_64": "amd64", "aarch64": "arm64"}
        m_arch = os.uname().machine
        go_arch = arch_map.get(m_arch, "amd64")
        
        tar_name = f"go{Config.GO_VERSION}.linux-{go_arch}.tar.gz"
        run_cmd(["wget", f"https://go.dev/dl/{tar_name}"])
        if os.path.exists("/usr/local/go"): shutil.rmtree("/usr/local/go")
        run_cmd(["tar", "-C", "/usr/local", "-xzf", tar_name])
        os.remove(tar_name)
        
        os.environ["PATH"] += ":/usr/local/go/bin"
    
    # 5. Build Caddy
    log_info("Building Caddy (Slow)...")
    run_cmd(["go", "install", "github.com/caddyserver/xcaddy/cmd/xcaddy@latest"], env=go_env)
    
    xcaddy = os.path.expanduser("~/go/bin/xcaddy")
    run_cmd([xcaddy, "build", "--with", "github.com/caddyserver/forwardproxy=github.com/klzgrad/forwardproxy@naive"], env=go_env)
    
    if os.path.exists("./caddy"):
        shutil.move("./caddy", Config.CADDY_BIN)
        run_cmd(["setcap", "cap_net_bind_service=+ep", Config.CADDY_BIN])
    else:
        log_error("Build failed.")

    # 6. Config
    os.makedirs("/etc/caddy", exist_ok=True)
    os.makedirs(Config.WEB_ROOT, exist_ok=True)
    with open(os.path.join(Config.WEB_ROOT, "index.html"), "w") as f:
        f.write("<h1>Welcome</h1>")

    caddy_conf = f"""
{{
  order forward_proxy before file_server
}}
:443, {domain} {{
  tls {email}
  forward_proxy {{
    basic_auth {user} {password}
    hide_ip
    hide_via
    probe_resistance
  }}
  file_server {{
    root {Config.WEB_ROOT}
  }}
}}
"""
    with open(Config.CADDY_FILE, "w") as f:
        f.write(caddy_conf)

    # 7. Systemd
    service = f"""[Unit]
Description=Caddy
After=network.target
[Service]
ExecStart={Config.CADDY_BIN} run --environ --config {Config.CADDY_FILE}
ExecReload={Config.CADDY_BIN} reload --config {Config.CADDY_FILE}
AmbientCapabilities=CAP_NET_BIND_SERVICE
[Install]
WantedBy=multi-user.target
"""
    with open(f"/etc/systemd/system/{Config.SERVICE_NAME}.service", "w") as f:
        f.write(service)
    
    # 8. Service Start
    run_cmd(["systemctl", "daemon-reload"])
    run_cmd(["systemctl", "enable", Config.SERVICE_NAME])
    run_cmd(["systemctl", "restart", Config.SERVICE_NAME])
    
    generate_qr(user, password, domain)

def service_action(action):
    run_cmd(["systemctl", action, Config.SERVICE_NAME], check=False)
    log_info(f"Service {action}ed.")

def show_log():
    subprocess.run(["journalctl", "-u", Config.SERVICE_NAME, "-n", "50", "--no-pager"])

def uninstall():
    c = input("Confirm Uninstall? [y/N]: ")
    if c.lower() != 'y': return
    service_action("stop")
    run_cmd(["systemctl", "disable", Config.SERVICE_NAME], check=False)
    
    for f in [Config.CADDY_BIN, f"/etc/systemd/system/{Config.SERVICE_NAME}.service"]:
        if os.path.exists(f): os.remove(f)
    print("Uninstalled.")

def generate_qr(user=None, password=None, domain=None):
    if not user:
        # Try to parse
        if not os.path.exists(Config.CADDY_FILE):
            log_error("No config found.")
        
        with open(Config.CADDY_FILE, "r") as f:
            content = f.read()
        
        # Regex is safer than grep/awk games
        auth_match = re.search(r"basic_auth\s+(\S+)\s+(\S+)", content)
        dom_match = re.search(r":443,\s+(\S+)", content)
        
        if auth_match and dom_match:
            user, password = auth_match.groups()
            domain = dom_match.group(1)
        else:
            log_error("Could not parse Caddyfile.")

    url = f"quic://{user}:{password}@{domain}"
    print(f"\n{Colors.HEADER}=== Client Config ==={Colors.ENDC}")
    print(f"URL: {Colors.BLUE}{url}{Colors.ENDC}")
    
    if shutil.which("qrencode"):
        print("Scannable QR Code:")
        run_cmd(["qrencode", "-t", "ANSIUTF8", url], check=False)
    else:
        log_warn("Install qrencode to see QR.")

def menu():
    while True:
        print(f"\n{Colors.HEADER}=== NaiveProxy Manager (Python) ==={Colors.ENDC}")
        print(" 1. Install")
        print(" 2. Start")
        print(" 3. Stop")
        print(" 4. Restart")
        print(" 5. Status")
        print(" 6. Logs")
        print(" 7. QR Code")
        print(" 8. Uninstall")
        print(" 0. Exit")
        c = input("Choice: ").strip()
        
        if c == "1": install_naive()
        elif c == "2": service_action("start")
        elif c == "3": service_action("stop")
        elif c == "4": service_action("restart")
        elif c == "5": service_action("status")
        elif c == "6": show_log()
        elif c == "7": generate_qr()
        elif c == "8": uninstall()
        elif c == "0": sys.exit(0)
        else: print("Invalid Code")

if __name__ == "__main__":
    check_root()
    parser = argparse.ArgumentParser()
    parser.add_argument("action", nargs="?", choices=["install", "start", "stop", "restart", "status", "log", "qr", "uninstall"])
    args = parser.parse_args()
    
    if args.action:
        if args.action == "install": install_naive()
        elif args.action == "status": service_action("status")
        elif args.action == "log": show_log()
        elif args.action == "qr": generate_qr()
        elif args.action == "uninstall": uninstall()
        else: service_action(args.action)
    else:
        menu()
