#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v openssl >/dev/null || { echo 'Install OpenSSL first.' >&2; exit 1; }
umask 077
if [[ ! -f .env ]]; then
  root_password=$(openssl rand -hex 24)
  user_password=$(openssl rand -hex 24)
  printf 'MYSQL_DATABASE=wordpress_slobodian\nMYSQL_ROOT_PASSWORD=%s\nMYSQL_USER=wp_slobodian\nMYSQL_PASSWORD=%s\n' "$root_password" "$user_password" > .env
  echo 'Created .env with random passwords.'
fi
key=nginx-conf/anastasiia-slobodian.key
cert=nginx-conf/anastasiia-slobodian.crt
if [[ ! -f "$key" || ! -f "$cert" ]] || ! openssl x509 -checkend 2592000 -noout -in "$cert" >/dev/null 2>&1; then
  if [[ ! -f "$key" ]]; then
    openssl genrsa -out "$key" 2048
  fi
  openssl req -new -x509 -key "$key" -out "$cert" -days 365 \
    -subj '/C=UA/ST=Lviv/L=Lviv/O=LPNU/OU=CAD/CN=anastasiia-slobodian.local' \
    -addext 'subjectAltName=DNS:anastasiia-slobodian.local,DNS:www.anastasiia-slobodian.local'
  echo 'Created or renewed certificate.'
  if command -v docker >/dev/null && docker compose ps --status running --services 2>/dev/null | grep -qx webserver-slobodian; then
    docker compose exec -T webserver-slobodian nginx -t
    docker compose exec -T webserver-slobodian nginx -s reload
  fi
else
  echo 'Certificate is valid for at least 30 more days.'
fi
openssl x509 -in "$cert" -noout -subject -dates
