#!/usr/bin/env bash
# Bu bilgisayarda çalışır: sunucuya atılacak tek dosyayı üretir (dist/kalkan-sunucu.tar.gz).
# İçinde kaynak kod, .env dosyaları, veritabanının bir kopyası ve WhatsApp oturumu vardır: ANAHTAR İÇERİR, paylaşmayın.
# Kullanım: deploy/paketle.sh [--oturumsuz] [--veritabanisiz]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

with_auth=1
with_db=1
for arg in "$@"; do
  case "$arg" in
    --oturumsuz) with_auth=0 ;;
    --veritabanisiz) with_db=0 ;;
    *) echo "Bilinmeyen seçenek: $arg"; exit 1 ;;
  esac
done

for file in api/.env engine/.env; do
  [ -f "$file" ] || { echo "Eksik: $file (.env.example dosyasından kopyalayıp doldurun)."; exit 1; }
done

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
dest="$stage/kalkan"
mkdir -p "$dest"

# Repodaki ve henüz eklenmemiş ama yok sayılmayan dosyalar (yalnızca sunucuda gerekenler).
git ls-files -z --cached --others --exclude-standard api engine Whatsapp deploy | tar --null -T - -cf - | tar -xf - -C "$dest"

# Repoya girmeyen ayarlar.
cp api/.env "$dest/api/.env"
cp engine/.env "$dest/engine/.env"
[ -f Whatsapp/.env ] && cp Whatsapp/.env "$dest/Whatsapp/.env"
[ -f deploy/.env ] && cp deploy/.env "$dest/deploy/.env"

if [ "$with_db" -eq 1 ] && [ -f api/data/kalkan.db ]; then
  mkdir -p "$dest/api/data"
  # Açık bir API varken de tutarlı kopya alınır.
  python3 -c 'import sqlite3, sys; s = sqlite3.connect(sys.argv[1]); d = sqlite3.connect(sys.argv[2]); s.backup(d); d.close(); s.close()' \
    api/data/kalkan.db "$dest/api/data/kalkan.db"
  echo "Veritabanı eklendi (gruplar ve kayıtlı kişiler taşınır)."
fi

if [ "$with_auth" -eq 1 ] && [ -n "$(ls -A Whatsapp/auth 2>/dev/null)" ]; then
  mkdir -p "$dest/Whatsapp/auth"
  cp -a Whatsapp/auth/. "$dest/Whatsapp/auth/"
  echo "WhatsApp oturumu eklendi. Sunucu açılmadan önce bu bilgisayardaki botu durdurun:"
  echo "  aynı oturum iki yerde açık kalırsa WhatsApp ikisini de düşürür."
fi

mkdir -p dist
chmod 700 "$dest/deploy/kur.sh"
tar -czf dist/kalkan-sunucu.tar.gz -C "$stage" kalkan
chmod 600 dist/kalkan-sunucu.tar.gz
echo
echo "Hazır: dist/kalkan-sunucu.tar.gz ($(du -h dist/kalkan-sunucu.tar.gz | cut -f1))"
echo "Sunucuya atıp kurmak için (SUNUCU yerine kendi adresinizi yazın):"
echo "  scp dist/kalkan-sunucu.tar.gz root@SUNUCU: && ssh -t root@SUNUCU 'tar xzf kalkan-sunucu.tar.gz && kalkan/deploy/kur.sh'"
