#!/bin/bash

set -u

para="victorasenor@gmail.com"
desde="${BOLETIN_SENDER_MAIL:-Boletín Laudate <boletin@nscristiandad.es>}"
region="${AWS_REGION:-eu-south-2}"
lista="nsc"
topic=""
produccion=false
dry_run=false
delay="0.15"
sin_prefijo=false
plantilla_json=""

uso() {
	printf "Envía el correo del boletín mediante Amazon SES (aws sesv2 send-email).

USO: utils/scripts/enviar-correo-boletin.sh [OPCIONES] PLANTILLA_JSON

Por defecto funciona en MODO PRUEBA y envía únicamente a victorasenor@gmail.com
con prefijo \"[PRUEBA] \" en el asunto.

OPCIONES:
	--para EMAIL       Destinatario en modo prueba (por defecto: victorasenor@gmail.com).
	--desde EMAIL      Dirección remitente (por defecto: \$BOLETIN_SENDER_MAIL o Boletín Laudate <boletin@nscristiandad.es>).
	--region REGION    Región AWS (por defecto: \$AWS_REGION o eu-south-2).
	--lista NOMBRE     Lista de contactos SES (por defecto: nsc).
	--topic NOMBRE     Topic SES (por defecto: prueba en modo prueba; Boletin en --produccion).
	--produccion       Envía a todos los contactos OPT_IN del topic (exige confirmación).
	--dry-run          Valida y muestra el resumen sin enviar ningún correo.
	--delay SEGUNDOS   Pausa entre envíos en modo producción (por defecto: 0.15).
	--sin-prefijo      Omite el prefijo \"[PRUEBA] \" en el asunto en modo prueba.
	-h, --help         Muestra este mensaje.
"
}

require_value() {
	if [[ $# -lt 2 || -z "$2" ]]; then
		printf "La opción %s requiere un valor.\n" "$1" >&2
		exit 1
	fi
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--para)
			require_value "$1" "${2:-}"
			para="$2"
			shift 2
			;;
		--para=*)
			para="${1#*=}"
			shift
			;;
		--desde)
			require_value "$1" "${2:-}"
			desde="$2"
			shift 2
			;;
		--desde=*)
			desde="${1#*=}"
			shift
			;;
		--region)
			require_value "$1" "${2:-}"
			region="$2"
			shift 2
			;;
		--region=*)
			region="${1#*=}"
			shift
			;;
		--lista)
			require_value "$1" "${2:-}"
			lista="$2"
			shift 2
			;;
		--lista=*)
			lista="${1#*=}"
			shift
			;;
		--topic)
			require_value "$1" "${2:-}"
			topic="$2"
			shift 2
			;;
		--topic=*)
			topic="${1#*=}"
			shift
			;;
		--produccion)
			produccion=true
			shift
			;;
		--dry-run)
			dry_run=true
			shift
			;;
		--delay)
			require_value "$1" "${2:-}"
			delay="$2"
			shift 2
			;;
		--delay=*)
			delay="${1#*=}"
			shift
			;;
		--sin-prefijo)
			sin_prefijo=true
			shift
			;;
		-h|--help)
			uso
			exit 0
			;;
		--)
			shift
			break
			;;
		-*)
			printf "Opción desconocida: %s\n" "$1" >&2
			exit 1
			;;
		*)
			if [[ -n "$plantilla_json" ]]; then
				printf "Solo se acepta un archivo PLANTILLA_JSON.\n" >&2
				exit 1
			fi
			plantilla_json="$1"
			shift
			;;
	esac
done

if [[ -z "$plantilla_json" && $# -gt 0 ]]; then
	plantilla_json="$1"
fi

if [[ -z "$plantilla_json" ]]; then
	printf "Falta la ruta a PLANTILLA_JSON.\n" >&2
	exit 1
fi

if [[ ! -f "$plantilla_json" ]]; then
	printf "No existe el archivo: %s\n" "$plantilla_json" >&2
	exit 1
fi

for cmd in jq aws python3; do
	if ! command -v "$cmd" >/dev/null 2>&1; then
		printf "Falta el comando: %s\n" "$cmd" >&2
		exit 1
	fi
done

jq -e '
	def nonempty: type == "string" and (gsub("^\\s+|\\s+$"; "") | length > 0);
	(.TemplateContent.Subject | nonempty) and
	(.TemplateContent.Text | nonempty) and
	(.TemplateContent.Html | nonempty)
' "$plantilla_json" >/dev/null || {
	printf "El JSON no tiene TemplateContent.Subject, Text y Html válidos: %s\n" "$plantilla_json" >&2
	exit 1
}

if [[ -z "$topic" ]]; then
	if [[ "$produccion" == true ]]; then
		topic="Boletin"
	else
		topic="prueba"
	fi
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

asunto_base="$(jq -r '.TemplateContent.Subject' "$plantilla_json")"
if [[ "$produccion" == true || "$sin_prefijo" == true ]]; then
	asunto="$asunto_base"
else
	asunto="[PRUEBA] $asunto_base"
fi

construir_payload() {
	local destinatario="$1"
	local salida="$2"
	jq -n \
		--slurpfile tpl "$plantilla_json" \
		--arg from "$desde" \
		--arg to "$destinatario" \
		--arg lista "$lista" \
		--arg topic "$topic" \
		--arg subject "$asunto" \
		'{
			FromEmailAddress: $from,
			Destination: { ToAddresses: [$to] },
			ListManagementOptions: {
				ContactListName: $lista,
				TopicName: $topic
			},
			Content: {
				Simple: {
					Subject: { Data: $subject, Charset: "UTF-8" },
					Body: {
						Text: { Data: $tpl[0].TemplateContent.Text, Charset: "UTF-8" },
						Html: { Data: $tpl[0].TemplateContent.Html, Charset: "UTF-8" }
					}
				}
			}
		}' > "$salida"
}

if [[ "$produccion" == false ]]; then
	payload_file="$tmp_dir/payload.json"
	construir_payload "$para" "$payload_file"

	printf "Modo:         PRUEBA\n"
	printf "Región:       %s\n" "$region"
	printf "Remitente:    %s\n" "$desde"
	printf "Destinatario: %s\n" "$para"
	printf "Lista/Topic:  %s / %s\n" "$lista" "$topic"
	printf "Asunto:       %s\n" "$asunto"

	if [[ "$dry_run" == true ]]; then
		jq . "$payload_file" >/dev/null || {
			printf "[FAIL] Payload JSON inválido.\n" >&2
			exit 1
		}
		printf "[DRY-RUN] No se ha enviado ningún correo.\n"
		exit 0
	fi

	resp="$(aws sesv2 send-email --region "$region" --cli-input-json "file://$payload_file" --output json)" || {
		printf "[FAIL] Error enviando correo de prueba a %s.\n" "$para" >&2
		exit 1
	}
	msg_id="$(printf '%s' "$resp" | jq -r '.MessageId // "desconocido"')"
	printf "[OK] Enviado a %s (MessageId: %s)\n" "$para" "$msg_id"
	exit 0
fi

# Modo producción
filtro_file="$tmp_dir/filter.json"
jq -n --arg topic "$topic" '{
	FilteredStatus: "OPT_IN",
	TopicFilter: {
		TopicName: $topic,
		UseDefaultIfPreferenceUnavailable: false
	}
}' > "$filtro_file"

contacts_file="$tmp_dir/contacts.txt"
: > "$contacts_file"
next_token=""

while true; do
	args=(
		sesv2 list-contacts
		--region "$region"
		--contact-list-name "$lista"
		--filter "file://$filtro_file"
		--page-size 1000
		--output json
	)
	if [[ -n "$next_token" ]]; then
		args+=(--next-token "$next_token")
	fi

	page="$(aws "${args[@]}")" || {
		printf "[FAIL] Error obteniendo contactos OPT_IN de %s/%s.\n" "$lista" "$topic" >&2
		exit 1
	}

	printf '%s' "$page" | jq -r '.Contacts[]?.EmailAddress // empty' >> "$contacts_file"
	next_token="$(printf '%s' "$page" | jq -r '.NextToken // empty')"
	if [[ -z "$next_token" ]]; then
		break
	fi
done

mapfile -t destinatarios < <(awk 'NF' "$contacts_file")
total="${#destinatarios[@]}"

printf "Modo:         PRODUCCION\n"
printf "Región:       %s\n" "$region"
printf "Remitente:    %s\n" "$desde"
printf "Lista/Topic:  %s / %s\n" "$lista" "$topic"
printf "Asunto:       %s\n" "$asunto"
printf "Destinatarios OPT_IN: %d\n" "$total"

if [[ "$total" -gt 0 ]]; then
	printf "Muestra (primeros 3):\n"
	for ((i = 0; i < total && i < 3; i++)); do
		printf "  - %s\n" "${destinatarios[$i]}"
	done
fi

if [[ "$dry_run" == true ]]; then
	printf "[DRY-RUN] No se ha enviado ningún correo.\n"
	exit 0
fi

if [[ "$total" -eq 0 ]]; then
	printf "[FAIL] No hay destinatarios OPT_IN en %s/%s.\n" "$lista" "$topic" >&2
	exit 1
fi

printf "Escribe ENVIAR para confirmar el envío a %d destinatarios: " "$total"
if [[ -r /dev/tty ]]; then
	read -r confirmacion </dev/tty
else
	read -r confirmacion
fi

if [[ "$confirmacion" != "ENVIAR" ]]; then
	printf "Envío cancelado.\n"
	exit 1
fi

log_file="/tmp/envio-boletin-$(date +%Y%m%d-%H%M%S).log"
: > "$log_file"
enviados=0
fallidos=0

for correo in "${destinatarios[@]}"; do
	payload_file="$tmp_dir/payload.json"
	construir_payload "$correo" "$payload_file"

	if resp="$(aws sesv2 send-email --region "$region" --cli-input-json "file://$payload_file" --output json 2>&1)"; then
		msg_id="$(printf '%s' "$resp" | jq -r '.MessageId // "desconocido"')"
		linea="[OK] $correo $msg_id"
		enviados=$((enviados + 1))
	else
		err="$(printf '%s' "$resp" | tr '\r\n' ' ')"
		linea="[FAIL] $correo $err"
		fallidos=$((fallidos + 1))
	fi

	printf '%s\n' "$linea" | tee -a "$log_file"
	sleep "$delay"
done

printf "Enviados: %d | Fallidos: %d | Log: %s\n" "$enviados" "$fallidos" "$log_file"
if [[ "$fallidos" -gt 0 ]]; then
	exit 1
fi
