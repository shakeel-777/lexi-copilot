#!/usr/bin/env bash
# ==============================================================================
# Lexi Copilot — One-Command Native Installer for Linux
# Architected & Created by Shakeel
# ==============================================================================

set -e

BOLD="\033[1m"
GREEN="\033[32m"
CYAN="\033[36m"
YELLOW="\033[33m"
RED="\033[31m"
RESET="\033[0m"

echo -e "${CYAN}${BOLD}"
cat << 'EOF'
  _               _   ____                 _ _       _   
 | |    _____  __(_) / ___|___  _ __  _ (_) | ___ | |_ 
 | |   / _ \ \/ /| | | |   / _ \| '_ \| | | |/ _ \| __|
 | |__|  __/>  < | | | |__| (_) | |_) | | | | (_) | |_ 
 |_____\___/_/\_\|_|  \____\___/| .__/|_|_|_|\___/ \__|
                                |_|                     
EOF
echo -e "${RESET}${BOLD}Native Dynamic Island AI Copilot & AirDrop for Linux${RESET}\n"

INSTALL_DIR="${HOME}/.local/share/mochi-copilot"
REPO_URL="https://github.com/shakeel-777/lexi-copilot.git"

# 1. Detect Package Manager and Install System Dependencies
echo -e "${CYAN}==>${RESET} Detecting system package manager..."
if command -v pacman >/dev/null 2>&1; then
    echo -e "${GREEN}==>${RESET} Arch Linux detected. Installing native dependencies via pacman..."
    sudo pacman -S --needed --noconfirm \
        git gtk4 libadwaita libportal python python-gobject python-cairo python-pillow \
        python-aiohttp python-qrcode xdotool xdg-desktop-portal libnotify iproute2
    sudo pacman -S --needed --noconfirm scrcpy || echo "Phone mirroring requires scrcpy. You can install it later."
elif command -v dnf >/dev/null 2>&1; then
    echo -e "${GREEN}==>${RESET} Fedora detected. Installing dependencies via dnf..."
    sudo dnf install -y \
        git gtk4 libadwaita libportal python3-gobject python3-cairo python3-pillow \
        python3-aiohttp python3-qrcode xdotool xdg-desktop-portal libnotify iproute
    sudo dnf install -y scrcpy || echo "Phone mirroring requires scrcpy. You can install it later."
elif command -v apt-get >/dev/null 2>&1; then
    echo -e "${GREEN}==>${RESET} Debian/Ubuntu detected. Installing dependencies via apt..."
    sudo apt-get update -qq
    sudo apt-get install -y \
        git gir1.2-gtk-4.0 gir1.2-adw-1 gir1.2-xdp-1.0 python3-gi python3-gi-cairo \
        python3-pil python3-aiohttp python3-qrcode xdotool xdg-desktop-portal libnotify-bin iproute2
    sudo apt-get install -y scrcpy || echo "Phone mirroring requires scrcpy. You can install it later."
else
    echo -e "${YELLOW}==>${RESET} Unrecognized package manager. Install the native Python, GTK, Libadwaita, and libportal packages for your distribution."
fi

# 2. Clone or Update Repository
if [ -d "${INSTALL_DIR}/.git" ]; then
    echo -e "${CYAN}==>${RESET} Updating existing installation at ${INSTALL_DIR}..."
    cd "${INSTALL_DIR}"
    git pull --ff-only origin master
elif [ -f "lexi.py" ]; then
    echo -e "${CYAN}==>${RESET} Running directly from repository directory: $(pwd)"
    INSTALL_DIR="$(pwd)"
else
    echo -e "${CYAN}==>${RESET} Cloning Lexi Copilot into ${INSTALL_DIR}..."
    mkdir -p "$(dirname "${INSTALL_DIR}")"
    git clone "${REPO_URL}" "${INSTALL_DIR}"
    cd "${INSTALL_DIR}"
fi

# 3. Check the same Python runtime the service and the launcher will use.
echo -e "${CYAN}==>${RESET} Verifying the desktop runtime..."
if ! (cd "${INSTALL_DIR}" && /usr/bin/python3 -c 'import aiohttp, qrcode, lexi; lexi.gi.require_foreign("cairo")'); then
    echo -e "${RED}Lexi could not load its native dependencies. Check the error above and retry.${RESET}" >&2
    exit 1
fi

# 4. Install Desktop Application Launcher
echo -e "${CYAN}==>${RESET} Registering desktop application..."
mkdir -p "${HOME}/.local/share/applications"
cat > "${HOME}/.local/share/applications/lexi.desktop" << DESKTOP_EOF
[Desktop Entry]
Name=Lexi Copilot
Comment=Autonomous Dynamic Island AI Desktop Companion & Screen Copilot
Exec=/usr/bin/python3 "${INSTALL_DIR}/lexi.py"
Icon=${INSTALL_DIR}/drop_web/icon-512.png
Terminal=false
Type=Application
Categories=Utility;Office;AI;
Keywords=AI;Copilot;Assistant;Screen;DynamicIsland;
DESKTOP_EOF
chmod +x "${HOME}/.local/share/applications/lexi.desktop"
mkdir -p "${HOME}/.local/bin"
if [ ! -e "${HOME}/.local/bin/lexi" ] && [ ! -L "${HOME}/.local/bin/lexi" ]; then
    ln -s "${INSTALL_DIR}/lexi.py" "${HOME}/.local/bin/lexi"
fi

# 5. Configure Systemd User Service (Permanent Dynamic Island Notch)
echo -e "${CYAN}==>${RESET} Configuring background systemd user service..."
mkdir -p "${HOME}/.config/systemd/user"
cat > "${HOME}/.config/systemd/user/lexi-island.service" << SERVICE_EOF
[Unit]
Description=Lexi Dynamic Island (Permanent Desktop Notch)
After=graphical-session-pre.target
PartOf=graphical-session.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 "${INSTALL_DIR}/lexi.py" --island
Restart=on-failure
RestartSec=3s
Environment=PYTHONUNBUFFERED=1

[Install]
WantedBy=graphical-session.target
SERVICE_EOF

if systemctl --user daemon-reload && systemctl --user enable lexi-island.service; then
    if systemctl --user is-active --quiet graphical-session.target; then
        systemctl --user restart lexi-island.service
        echo "Lexi Island service started. View its logs with journalctl --user -u lexi-island.service."
    else
        echo "Lexi Island will start with a supported graphical session."
    fi
else
    echo "The systemd user service was unavailable. Open Lexi Copilot from your application menu."
fi
echo "Lexi Copilot installed. Open Lexi Copilot from your application menu or run ~/.local/bin/lexi."
