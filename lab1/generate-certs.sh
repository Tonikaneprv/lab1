set -e
cd "$(dirname "$0")/nginx/certs"

for domain in notes.local second.local; do
  echo "== Генерирую сертификат для $domain =="
  openssl req -x509 -nodes -newkey rsa:2048 \
    -keyout "${domain}.key" \
    -out "${domain}.crt" \
    -days 365 \
    -subj "/CN=${domain}" \
    -addext "subjectAltName=DNS:${domain}"
done

echo
echo "Готово. Сертификаты лежат в $(pwd):"
ls -la ./*.crt ./*.key
