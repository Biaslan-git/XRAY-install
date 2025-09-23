#!/bin/bash

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}🚀 Установка XRay + Reality (без фаервола)...${NC}"

# Проверка root
if [ "$EUID" -ne 0 ]; then
    echo -e "${RED}Запустите с sudo!${NC}"
    exit 1
fi

# Проверка интернета
echo -e "${YELLOW}📡 Проверка интернета...${NC}"
if ! ping -c 2 8.8.8.8 &> /dev/null; then
    echo -e "${RED}❌ Нет интернета!${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Интернет есть${NC}"

# Получаем IP
SERVER_IP=$(curl -s ifconfig.me)
echo -e "${YELLOW}📍 IP сервера: $SERVER_IP${NC}"

# Ставим только нужное
echo -e "${YELLOW}📦 Ставим зависимости...${NC}"
apt update
apt install wget unzip -y

# Качаем XRay
echo -e "${YELLOW}📥 Качаем XRay...${NC}"
cd /tmp
wget -q https://github.com/XTLS/Xray-core/releases/download/v1.8.11/Xray-linux-64.zip

# Распаковываем
unzip -q -o Xray-linux-64.zip
mkdir -p /usr/local/bin/
cp xray /usr/local/bin/
chmod +x /usr/local/bin/xray

# Генерируем ключи
echo -e "${YELLOW}🔑 Генерируем ключи...${NC}"
XRAY_KEYS=$(/usr/local/bin/xray x25519)
PRIVATE_KEY=$(echo "$XRAY_KEYS" | grep "Private key:" | awk '{print $3}')
PUBLIC_KEY=$(echo "$XRAY_KEYS" | grep "Public key:" | awk '{print $3}')
UUID=$(cat /proc/sys/kernel/random/uuid)
SHORT_ID=$(openssl rand -hex 4)

# Выбираем сайт для маскировки
SITES=("mail.ru:443" "yandex.ru:443" "vk.com:443")
SITE=${SITES[$RANDOM % ${#SITES[@]}]}
DOMAIN=$(echo $SITE | cut -d: -f1)

echo -e "${YELLOW}🌐 Маскируем под: $DOMAIN${NC}"

# Создаем конфиг
echo -e "${YELLOW}⚙️ Создаем конфиг...${NC}"
mkdir -p /usr/local/etc/xray/

cat > /usr/local/etc/xray/config.json << EOF
{
  "log": {"loglevel": "warning"},
  "inbounds": [{
    "port": 443,
    "protocol": "vless",
    "settings": {
      "clients": [{
        "id": "$UUID",
        "flow": "xtls-rprx-vision"
      }],
      "decryption": "none"
    },
    "streamSettings": {
      "network": "tcp",
      "security": "reality",
      "realitySettings": {
        "show": false,
        "dest": "$SITE",
        "xver": 0,
        "serverNames": ["$DOMAIN", "www.$DOMAIN"],
        "privateKey": "$PRIVATE_KEY",
        "shortIds": ["$SHORT_ID"]
      }
    },
    "sniffing": {
      "enabled": true,
      "destOverride": ["http", "tls"]
    }
  }],
  "outbounds": [{
    "protocol": "freedom",
    "tag": "direct"
  }]
}
EOF

# Создаем службу
cat > /etc/systemd/system/xray.service << EOF
[Unit]
Description=Xray Service
After=network.target

[Service]
ExecStart=/usr/local/bin/xray run -config /usr/local/etc/xray/config.json
Restart=on-failure
User=root

[Install]
WantedBy=multi-user.target
EOF

# Запускаем
echo -e "${YELLOW}▶️ Запускаем XRay...${NC}"
systemctl daemon-reload
systemctl enable xray
systemctl start xray

sleep 2

if systemctl is-active --quiet xray; then
    echo -e "${GREEN}✅ XRay запущен!${NC}"
else
    echo -e "${RED}❌ Ошибка запуска${NC}"
    journalctl -u xray -n 5
    exit 1
fi

# Проверяем порт
if netstat -tulpn | grep -q :443; then
    echo -e "${GREEN}✅ Порт 443 открыт${NC}"
fi

# Выводим настройки
echo -e "${GREEN}"
echo "========================================"
echo "✅ ГОТОВО!"
echo "========================================"
echo "IP: $SERVER_IP"
echo "Порт: 443"
echo "UUID: $UUID"
echo "Public Key: $PUBLIC_KEY"
echo "Short ID: $SHORT_ID"
echo "SNI: $DOMAIN"
echo "========================================"
echo -e "${NC}"

echo -e "${YELLOW}⚡ Настройте клиент и проверяйте подключение!${NC}"
