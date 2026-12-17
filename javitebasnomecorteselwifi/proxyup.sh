#!/usr/bin/env bash
# vibecodeada gorda
set -euo pipefail
echo levantando proxy...
. .env

: "${ORACLE_IP:?Falta ORACLE_IP}"
: "${CF_API_TOKEN:?Falta CF_API_TOKEN}"
: "${CF_ACCOUNT_ID:?Falta CF_ACCOUNT_ID}"
: "${CF_ZONE_ID:?Falta CF_ZONE_ID}"
: "${CF_RECORD_NAME:?Falta CF_RECORD_NAME}"
: "${WORKER_NAME:?Falta WORKER_NAME}"

CADDY_HEALTH_URL="${CADDY_HEALTH_URL:-http://127.0.0.1:80/}"
WAIT_SECONDS=$((2 * 3600 + 30 * 60))
CF_API="https://api.cloudflare.com/client/v4"
BASE_DOMAIN="${CF_RECORD_NAME}"
TIENDA_WORKER_NAME="${TIENDA_WORKER_NAME:-$WORKER_NAME}"
APP_WORKER_NAME="${APP_WORKER_NAME:-$WORKER_NAME}"

echo estará activo $WAIT_SECONDS segundos...

TARGETS=(
	"${BASE_DOMAIN}:${WORKER_NAME}"
	"www.${BASE_DOMAIN}:${WORKER_NAME}"
	"tienda.${BASE_DOMAIN}:${TIENDA_WORKER_NAME}"
	"app.${BASE_DOMAIN}:${APP_WORKER_NAME}"
)

cf_req() {
	local method="$1" path="$2"
	shift 2
	curl -fsSL -X "$method" "${CF_API}${path}" \
		-H "Authorization: Bearer ${CF_API_TOKEN}" \
		-H "Content-Type: application/json" \
		"$@"
}

find_a_record_id() {
	local host="$1"
	cf_req GET "/zones/${CF_ZONE_ID}/dns_records?type=A&name=${host}" \
		| python3 -c 'import sys, json; d=json.load(sys.stdin); r=d.get("result") or []; print(r[0]["id"] if r else "")'
}

find_custom_domain_id() {
	local host="$1"
	cf_req GET "/accounts/${CF_ACCOUNT_ID}/workers/domains?zone_id=${CF_ZONE_ID}&hostname=${host}" \
		| python3 -c 'import sys, json; d=json.load(sys.stdin); r=d.get("result") or []; print(r[0]["id"] if r else "")'
}

revert_dns() {
	echo \ndesconectando proxy inverso...
	local entry host worker a_id
	for entry in "${TARGETS[@]}"; do
		host="${entry%%:*}"
		echo revirtiendo registro dns para $host...
		worker="${entry##*:}"
		a_id=$(find_a_record_id "$host")
		if [ -n "$a_id" ]; then
			cf_req DELETE "/zones/${CF_ZONE_ID}/dns_records/${a_id}" >/dev/null || true
		fi
		cf_req PUT "/accounts/${CF_ACCOUNT_ID}/workers/domains" \
			--data "$(printf '{"hostname":"%s","service":"%s","environment":"production","zone_id":"%s"}' "$host" "$worker" "$CF_ZONE_ID")" >/dev/null || true
	done
}
trap revert_dns EXIT

if command -v systemctl >/dev/null 2>&1 && systemctl list-unit-files caddy.service >/dev/null 2>&1; then
	sudo systemctl restart caddy
else
	pkill -x caddy || true
	nohup caddy run --config /etc/caddy/Caddyfile >/tmp/caddy.log 2>&1 &
fi

for _ in $(seq 1 30); do
	if curl -fsS -m 3 "$CADDY_HEALTH_URL" >/dev/null 2>&1; then
		break
	fi
	sleep 1
done

curl -fsS -m 5 "$CADDY_HEALTH_URL" >/dev/null 2>&1

for entry in "${TARGETS[@]}"; do
	host="${entry%%:*}"
	echo cambiando registro dns para $host...

	dom_id=$(find_custom_domain_id "$host")
	if [ -n "$dom_id" ]; then
		cf_req DELETE "/accounts/${CF_ACCOUNT_ID}/workers/domains/${dom_id}" >/dev/null
	fi

	a_id=$(find_a_record_id "$host")
	if [ -n "$a_id" ]; then
		cf_req DELETE "/zones/${CF_ZONE_ID}/dns_records/${a_id}" >/dev/null
	fi

	cf_req POST "/zones/${CF_ZONE_ID}/dns_records" \
		--data "$(printf '{"type":"A","name":"%s","content":"%s","proxied":false,"ttl":60}' "$host" "$ORACLE_IP")" >/dev/null
done

sleep 2
echo recargando caddy...
sudo systemctl reload caddy 2>/dev/null || true
echo todo en orden

sleep "$WAIT_SECONDS"
