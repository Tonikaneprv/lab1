
PASS=0
FAIL=0

check() {
  local description="$1"
  local expected="$2"
  local actual="$3"
  if [[ "$actual" == "$expected"* ]]; then
    echo "[OK]   $description (получили: $actual)"
    PASS=$((PASS + 1))
  else
    echo "[FAIL] $description (ожидали: $expected, получили: $actual)"
    FAIL=$((FAIL + 1))
  fi
}

echo "=================================================================="
echo "1. HTTP -> HTTPS редирект"
echo "=================================================================="
code=$(curl -s -o /dev/null -w "%{http_code}" http://notes.local/)
check "curl -I http://notes.local/ должен вернуть 301" "301" "$code"

if [[ "$1" == "failover" ]]; then
  echo
  echo "=================================================================="
  echo "Проверка отказоустойчивости (один бэкенд остановлен вручную)"
  echo "=================================================================="
  code=$(curl -s -k -o /dev/null -w "%{http_code}" https://notes.local/api/notes)
  check "/api/notes всё равно отвечает, несмотря на упавший инстанс" "200" "$code"
  echo
  echo "Итог: $PASS OK, $FAIL FAIL"
  exit 0
fi

echo
echo "=================================================================="
echo "2. Балансировка между двумя инстансами бэкенда"
echo "=================================================================="
echo "Идентификаторы инстансов на 5 запросов подряд (должны чередоваться):"
for i in 1 2 3 4 5; do
  instance=$(curl -s -k -D - -o /dev/null https://notes.local/api/notes | grep -i "X-Backend-Instance" | tr -d '\r')
  echo "  запрос $i -> $instance"
done

echo
echo "=================================================================="
echo "3. Базовая авторизация на /admin"
echo "=================================================================="
code=$(curl -s -k -o /dev/null -w "%{http_code}" https://notes.local/admin)
check "запрос на /admin без пароля должен вернуть 401" "401" "$code"

code=$(curl -s -k -u admin:admin123 -o /dev/null -w "%{http_code}" https://notes.local/admin)
check "запрос на /admin с правильным логином/паролем должен вернуть 200" "200" "$code"

echo
echo "=================================================================="
echo "4. Ограничение частоты запросов (limit_req) на /api"
echo "=================================================================="
echo "Быстро шлём 15 запросов подряд, ждём хотя бы один 429:"
got_429=0
for i in $(seq 1 15); do
  code=$(curl -s -k -o /dev/null -w "%{http_code}" https://notes.local/api/notes)
  echo "  запрос $i -> $code"
  if [[ "$code" == "429" ]]; then
    got_429=1
  fi
done
if [[ "$got_429" == "1" ]]; then
  echo "[OK]   среди быстрых запросов встретился 429"
  PASS=$((PASS + 1))
else
  echo "[FAIL] 429 не встретился — возможно, лимит слишком мягкий или запросы шли недостаточно быстро"
  FAIL=$((FAIL + 1))
fi

echo
echo "=================================================================="
echo "5. Виртуальные хосты: чужой домен не отдаёт чужого содержимого"
echo "=================================================================="
body=$(curl -s -k https://second.local/)
if echo "$body" | grep -q "второй сайт"; then
  echo "[OK]   second.local отдаёт свою страницу, а не notes.local"
  PASS=$((PASS + 1))
else
  echo "[FAIL] second.local отдал что-то не то"
  FAIL=$((FAIL + 1))
fi

echo
echo "=================================================================="
echo "6. Alias: /docs отдаёт содержимое отдельной папки"
echo "=================================================================="
code=$(curl -s -k -o /dev/null -w "%{http_code}" https://notes.local/docs/api.md)
check "/docs/api.md должен отдаваться (200)" "200" "$code"

echo
echo "=================================================================="
echo "7. Своя страница 404"
echo "=================================================================="
code=$(curl -s -k -o /dev/null -w "%{http_code}" https://notes.local/no-such-page)
check "запрос несуществующей страницы должен вернуть 404" "404" "$code"
body=$(curl -s -k https://notes.local/no-such-page)
if echo "$body" | grep -q "своя страница ошибки"; then
  echo "[OK]   это именно наша кастомная 404, а не заглушка nginx"
  PASS=$((PASS + 1))
else
  echo "[FAIL] похоже, отдаётся не наша страница 404"
  FAIL=$((FAIL + 1))
fi

echo
echo "=================================================================="
echo "Итог: $PASS OK, $FAIL FAIL"
echo "=================================================================="
echo
echo "Не забудьте отдельно проверить отказоустойчивость:"
echo "  1) остановите один из двух backend-процессов (Ctrl+C)"
echo "  2) запустите: ./check.sh failover"
