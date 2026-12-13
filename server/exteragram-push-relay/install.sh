#!/usr/bin/env bash
set -euo pipefail

echo "=== exteraGram iOS 26 — Установка Linux Push Relay ==="

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

if ! command -v python3 >/dev/null 2>&1; then
  echo "Установите python3 и python3-venv: sudo apt update && sudo apt install -y python3 python3-venv"
  exit 1
fi

if [ ! -d ".venv" ]; then
  python3 -m venv .venv
fi

.venv/bin/pip install --upgrade pip >/dev/null
.venv/bin/pip install -r requirements.txt

if [ ! -f ".env" ]; then
  cp .env.example .env
  echo ""
  echo "Файл .env создан. Введите параметры (можно отредактировать позже в $SCRIPT_DIR/.env):"
  read -rp "Telegram API ID (my.telegram.org): " TG_ID
  read -rp "Telegram API Hash: " TG_HASH
  read -rp "Bark Device Key (из приложения Bark на iPhone): " BARK_KEY
  read -rp "Bark AES-256 Key (опционально, Enter чтобы пропустить): " AES_KEY

  sed -i "s|^TG_API_ID=.*|TG_API_ID=${TG_ID}|" .env
  sed -i "s|^TG_API_HASH=.*|TG_API_HASH=${TG_HASH}|" .env
  sed -i "s|^BARK_DEVICE_KEY=.*|BARK_DEVICE_KEY=${BARK_KEY}|" .env
  sed -i "s|^BARK_AES_KEY_HEX=.*|BARK_AES_KEY_HEX=${AES_KEY}|" .env
fi

echo ""
echo "Шаг 1: Авторизация MTProto-сессии (один раз)..."
.venv/bin/python relay.py --login
chmod 600 data/*.session 2>/dev/null || true

SERVICE_FILE="/etc/systemd/system/exteragram-relay.service"
if command -v systemctl >/dev/null 2>&1; then
  echo ""
  echo "Шаг 2: Настройка автозапуска systemd ($SERVICE_FILE)..."
  sudo tee "$SERVICE_FILE" >/dev/null <<EOF
[Unit]
Description=exteraGram iOS Self-Hosted MTProto Push Relay
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=$SCRIPT_DIR
ExecStart=$SCRIPT_DIR/.venv/bin/python $SCRIPT_DIR/relay.py
Restart=always
RestartSec=5
User=$(whoami)

[Install]
WantedBy=multi-user.target
EOF
  sudo systemctl daemon-reload
  sudo systemctl enable --now exteragram-relay.service
  sudo systemctl status exteragram-relay.service --no-pager -l | head -n 15
  echo ""
  echo "Готово! Логи: journalctl -u exteragram-relay -f"
else
  echo "systemd не найден — запускайте вручную: .venv/bin/python relay.py"
fi
