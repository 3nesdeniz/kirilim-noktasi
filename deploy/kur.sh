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
if ! grep -qE '^DOMAIN=.+' .env; then
  ip=$(curl -4 -fsS https://api.ipify.org)
  sed -i '/^DOMAIN=/d' .env
  echo "DOMAIN=${ip//./-}.sslip.io" >> .env
fi
domain=$(grep -E '^DOMAIN=' .env | cut -d= -f2-)

mkdir -p ../api/data ../Whatsapp/auth
$SUDO docker compose up -d --build --remove-orphans

echo
echo "Hazır. Uygulamanın adresi: https://$domain"
echo "  Deneme: curl https://$domain/health  (sertifika ilk dakikada alınır)"
if [ -z "$(ls -A ../Whatsapp/auth 2>/dev/null)" ]; then
  echo "WhatsApp oturumu yok. QR kodu için: cd $(pwd) && ${SUDO:+$SUDO }docker compose logs -f whatsapp"
  echo "  Telefonda: WhatsApp > Bağlı cihazlar > Cihaz bağla"
fi
echo "Durum: cd $(pwd) && ${SUDO:+$SUDO }docker compose ps"
