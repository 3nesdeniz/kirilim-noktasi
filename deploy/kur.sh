#!/usr/bin/env bash
# Sunucuda tek komutla kurar ya da günceller: Docker yoksa kurar, imajları derler, her şeyi başlatır.
# Kullanım: kalkan/deploy/kur.sh   (root ya da sudo yetkili kullanıcı)
set -euo pipefail
cd "$(dirname "$0")"

SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi

for file in ../api/.env ../engine/.env; do
  [ -f "$file" ] || { echo "Eksik: deploy/$file. Paketi deploy/paketle.sh ile yeniden üretin."; exit 1; }
done

if ! command -v docker >/dev/null 2>&1 || ! $SUDO docker compose version >/dev/null 2>&1; then
  echo "Docker kuruluyor..."
  curl -fsSL https://get.docker.com | $SUDO sh
fi
$SUDO systemctl enable --now docker >/dev/null 2>&1 || true

if [ ! -f .env ]; then cp .env.example .env; fi
setting() { grep -E "^$1=" .env | tail -1 | cut -d= -f2- || true; }
mode=$(setting MOD); mode=${mode:-http}
port=$(setting API_PORT); [ "$mode" = http ] && [ -z "$port" -o "$port" = 5080 ] && port=47321
ip=$(curl -4 -fsS https://api.ipify.org || hostname -I | awk '{print $1}')

mkdir -p ../api/data ../Whatsapp/auth

if [ "$mode" = https ]; then
  domain=$(setting DOMAIN)
  if [ -z "$domain" ]; then
    domain="${ip//./-}.sslip.io"
    sed -i '/^DOMAIN=/d' .env
    echo "DOMAIN=$domain" >> .env
  fi
  API_BIND=127.0.0.1 API_PORT=5080 DOMAIN="$domain" \
    $SUDO docker compose --profile https up -d --build --remove-orphans
  address="https://$domain"
else
  # Önceki bir https denemesinden kalan Caddy kapsayıcısı kaldırılır.
  $SUDO docker compose --profile https rm -sf caddy >/dev/null 2>&1 || true
  API_BIND=0.0.0.0 API_PORT="$port" $SUDO docker compose up -d --build --remove-orphans
  if command -v ufw >/dev/null 2>&1 && $SUDO ufw status 2>/dev/null | grep -q "Status: active"; then
    $SUDO ufw allow "$port/tcp" >/dev/null
  fi
  address="http://$ip:$port"
fi

echo
echo "Hazır. Uygulamanın adresi: $address"
echo "  Deneme: curl $address/health"
echo "  Uygulama: flutter build apk --dart-define=KALKAN_BACKEND_URL=$address"
if [ -z "$(ls -A ../Whatsapp/auth 2>/dev/null)" ]; then
  echo "WhatsApp oturumu yok. QR kodu için: cd $(pwd) && ${SUDO:+$SUDO }docker compose logs -f whatsapp"
  echo "  Telefonda: WhatsApp > Bağlı cihazlar > Cihaz bağla"
fi
echo "Durum: cd $(pwd) && ${SUDO:+$SUDO }docker compose ps"
