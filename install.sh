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
apt install curl -y

# ПРОСТАЯ настройка фаервола через iptables (без UFW!)
echo -e "${YELLOW}🔥 Настройка фаервола...${NC}"

# Останавливаем и отключаем UFW если установлен
systemctl stop ufw 2>/dev/null
systemctl disable ufw 2>/dev/null

# Сбрасываем все правила iptables
iptables -F
iptables -X
iptables -t nat -F
iptables -t nat -X
ip6tables -F
ip6tables -X

# Базовые правила безопасности
iptables -P INPUT DROP
iptables -P FORWARD DROP
iptables -P OUTPUT ACCEPT

# Разрешаем localhost
iptables -A INPUT -i lo -j ACCEPT
iptables -A OUTPUT -o lo -j ACCEPT

# Разрешаем установленные соединения
iptables -A INPUT -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

# Разрешаем SSH (порт 22) - ВАЖНО!
iptables -A INPUT -p tcp --dport 22 -j ACCEPT

# Разрешаем XRay (порт 443)
iptables -A INPUT -p tcp --dport 443 -j ACCEPT

# Для IPv6 (если используется)
ip6tables -P INPUT DROP
ip6tables -P FORWARD DROP
ip6tables -P OUTPUT ACCEPT
ip6tables -A INPUT -i lo -j ACCEPT
ip6tables -A INPUT -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
ip6tables -A INPUT -p tcp --dport 22 -j ACCEPT
ip6tables -A INPUT -p tcp --dport 443 -j ACCEPT

echo -e "${GREEN}✅ Фаервол настроен через iptables${NC}"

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
else
    echo -e "${RED}❌ Порт 443 не слушается${NC}"
fi

# Сохраняем правила iptables
echo -e "${YELLOW}💾 Сохранение правил фаервола...${NC}"
apt install iptables-persistent -y
netfilter-persistent save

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

# Создание файла с настройками
cat > /root/xray-config.txt << EOF
XRay Reality Configuration
==========================

SERVER INFO:
------------
IP Address: $SERVER_IP
Port: 443
Generated: $(date)

FIREWALL STATUS:
----------------
Port 22 (SSH): OPEN
Port 443 (XRay): OPEN
Other ports: BLOCKED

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

FIREWALL RULES:
---------------
• SSH (port 22): ALLOW
• XRay (port 443): ALLOW  
• All other ports: DENY

TROUBLESHOOTING:
----------------
• Проверить статус: systemctl status xray
• Посмотреть логи: journalctl -u xray -f
• Проверить порты: netstat -tulpn | grep :443
• Правила фаервола: iptables -L -n
EOF

echo -e "${GREEN}📁 Полные настройки сохранены в: /root/xray-config.txt${NC}"

# Финальная проверка
echo -e "${YELLOW}⏳ Выполняем финальную проверку...${NC}"
sleep 2

if systemctl is-active --quiet xray && netstat -tulpn | grep -q :443; then
    echo -e "${GREEN}✅ Всё работает отлично! Можете настраивать клиент.${NC}"
    echo -e "${YELLOW}🔧 Проверьте подключение с клиента${NC}"
else
    echo -e "${RED}❌ Есть проблемы с запуском. Проверьте логи.${NC}"
fi
