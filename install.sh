#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}🚀 Начинаем установку XRay + Reality...${NC}"

# Проверка root-прав
if [ "$EUID" -ne 0 ]; then
    echo -e "${RED}❌ Запустите скрипт с sudo!${NC}"
    exit 1
fi

# Получаем внешний IP сервера
SERVER_IP=$(curl -s ifconfig.me)

# Обновление системы
echo -e "${YELLOW}📦 Обновление системы...${NC}"
apt update && apt upgrade -y
apt install curl ufw -y

# Настройка фаервола (БЕЗОПАСНО - сначала разрешаем SSH)
echo -e "${YELLOW}🔥 Настройка фаервола...${NC}"
ufw allow ssh
ufw allow 443/tcp
ufw --force enable

# Установка XRay
echo -e "${YELLOW}📥 Установка XRay...${NC}"
bash -c "$(curl -L https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install

# Генерация ключей
echo -e "${YELLOW}🔑 Генерация ключей...${NC}"
XRAY_KEYS=$(/usr/local/bin/xray x25519)
PRIVATE_KEY=$(echo "$XRAY_KEYS" | grep "Private key:" | awk '{print $3}')
PUBLIC_KEY=$(echo "$XRAY_KEYS" | grep "Public key:" | awk '{print $3}')
UUID=$(cat /proc/sys/kernel/random/uuid)
SHORT_ID1=$(openssl rand -hex 4)

# Выбор российского сайта для маскировки
RUSSIAN_SITES=(
    "mail.ru:443"
    "yandex.ru:443" 
    "vk.com:443"
    "avito.ru:443"
    "wildberries.ru:443"
    "ozon.ru:443"
    "sberbank.ru:443"
    "tinkoff.ru:443"
)

# Случайный выбор сайта из списка
SELECTED_SITE=${RUSSIAN_SITES[$RANDOM % ${#RUSSIAN_SITES[@]}]}
SITE_DOMAIN=$(echo $SELECTED_SITE | cut -d: -f1)

echo -e "${YELLOW}🌐 Выбран сайт для маскировки: $SITE_DOMAIN${NC}"

# Создание конфигурации XRay
echo -e "${YELLOW}⚙️ Создание конфигурации...${NC}"
cat > /usr/local/etc/xray/config.json << EOF
{
  "log": {
    "loglevel": "warning"
  },
  "inbounds": [
    {
      "port": 443,
      "protocol": "vless",
      "settings": {
        "clients": [
          {
            "id": "$UUID",
            "flow": "xtls-rprx-vision"
          }
        ],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "tcp",
        "security": "reality",
        "realitySettings": {
          "show": false,
          "dest": "$SELECTED_SITE",
          "xver": 0,
          "serverNames": [
            "$SITE_DOMAIN",
            "www.$SITE_DOMAIN"
          ],
          "privateKey": "$PRIVATE_KEY",
          "shortIds": [
            "$SHORT_ID1"
          ]
        }
      },
      "sniffing": {
        "enabled": true,
        "destOverride": [
          "http",
          "tls"
        ]
      }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom",
      "tag": "direct"
    }
  ]
}
EOF

# Проверка конфига перед запуском
echo -e "${YELLOW}🔍 Проверка конфигурации...${NC}"
if ! /usr/local/bin/xray run -test -config /usr/local/etc/xray/config.json; then
    echo -e "${RED}❌ Ошибка в конфигурации XRay${NC}"
    echo -e "${YELLOW}Проверяем конфиг...${NC}"
    cat /usr/local/etc/xray/config.json
    exit 1
fi

# Запуск XRay
echo -e "${YELLOW}▶️ Запуск XRay...${NC}"
systemctl enable xray
systemctl start xray

# Проверка установки
echo -e "${YELLOW}✅ Проверка установки...${NC}"
sleep 5

if systemctl is-active --quiet xray; then
    echo -e "${GREEN}✅ XRay успешно запущен!${NC}"
else
    echo -e "${RED}❌ Ошибка запуска XRay${NC}"
    journalctl -u xray -n 10 --no-pager
    exit 1
fi

# Проверка порта
echo -e "${YELLOW}🔍 Проверка работы на порту 443...${NC}"
if netstat -tulpn | grep -q :443; then
    echo -e "${GREEN}✅ Порт 443 открыт и слушается${NC}"
    
    # Проверяем какой процесс слушает порт
    LISTENER=$(netstat -tulpn | grep :443 | awk '{print $7}')
    echo -e "${YELLOW}📡 Порт 443 слушает: $LISTENER${NC}"
else
    echo -e "${RED}❌ Порт 443 не слушается${NC}"
fi

# Вывод информации для подключения
echo -e "${GREEN}"
echo "================================================"
echo "🎉 УСТАНОВКА ЗАВЕРШЕНА!"
echo "================================================"
echo "📋 ДАННЫЕ ДЛЯ ПОДКЛЮЧЕНИЯ:"
echo ""
echo "📍 Адрес сервера: $SERVER_IP"
echo "🔢 Порт: 443"
echo "🔑 UUID: $UUID"
echo "🗝️ Public Key: $PUBLIC_KEY"
echo "🆔 Short ID: $SHORT_ID1"
echo "🌐 SNI (Server Name): $SITE_DOMAIN"
echo ""
echo "🔧 ПАРАМЕТРЫ ПРОТОКОЛА:"
echo "   Протокол: vless + reality"
echo "   Flow: xtls-rprx-vision"
echo "   Сеть: tcp"
echo "   Безопасность: reality"
echo ""
echo "🎭 Маскировка под: $SITE_DOMAIN"
echo "================================================"
echo -e "${NC}"

# Варианты использования
echo -e "${YELLOW}💡 ВАРИАНТЫ ПОДКЛЮЧЕНИЯ:${NC}"
echo ""
echo "1. 📱 Прямое подключение по IP:"
echo "   • Адрес: $SERVER_IP"
echo "   • Порт: 443"
echo "   • ID: $UUID"
echo "   • Public Key: $PUBLIC_KEY"
echo "   • Short ID: $SHORT_ID1"
echo "   • SNI: $SITE_DOMAIN"
echo ""
echo "2. 🌐 Через домен + Cloudflare (рекомендуется):"
echo "   • Купите домен или используйте бесплатный"
echo "   • В Cloudflare: A-запись ваш-домен → $SERVER_IP"
echo "   • Включите оранжевое облачко"
echo "   • Адрес: ваш-домен (вместо IP)"
echo ""

# Создание файла с настройками
cat > /root/xray-config.txt << EOF
XRay Reality Configuration
==========================

SERVER INFO:
------------
IP Address: $SERVER_IP
Port: 443
Generated: $(date)

CLIENT CONFIGURATION:
---------------------
Type: vless
Address: $SERVER_IP
Port: 443
ID (UUID): $UUID
Flow: xtls-rprx-vision
Encryption: none

REALITY SETTINGS:
-----------------
Security: reality
Network: tcp
Public Key: $PUBLIC_KEY
Short ID: $SHORT_ID1
SNI (Server Name): $SITE_DOMAIN
Masked as: $SITE_DOMAIN

QUICK CONFIG URL (для некоторых клиентов):
------------------------------------------
vless://$UUID@$SERVER_IP:443?encryption=none&flow=xtls-rprx-vision&security=reality&sni=$SITE_DOMAIN&fp=chrome&pbk=$PUBLIC_KEY&sid=$SHORT_ID1&type=tcp#XRay-Reality

USAGE INSTRUCTIONS:
-------------------
1. Установите клиент (v2rayN, Shadowrocket, etc.)
2. Добавьте новую конфигурацию
3. Заполните параметры как указано выше
4. Включите подключение

TROUBLESHOOTING:
----------------
• Проверить статус: systemctl status xray
• Посмотреть логи: journalctl -u xray -f
• Перезапустить: systemctl restart xray
EOF

echo -e "${GREEN}📁 Полные настройки сохранены в: /root/xray-config.txt${NC}"
echo -e "${YELLOW}🔧 Для просмотра логов: journalctl -u xray -f${NC}"
echo -e "${YELLOW}🔄 Для перезапуска: systemctl restart xray${NC}"

# Финальная проверка
echo -e "${YELLOW}⏳ Выполняем финальную проверку...${NC}"
sleep 2

if systemctl is-active --quiet xray && netstat -tulpn | grep -q :443; then
    echo -e "${GREEN}✅ Всё работает отлично! Можете настраивать клиент.${NC}"
else
    echo -e "${RED}❌ Есть проблемы с запуском. Проверьте логи.${NC}"
fi
