#!/usr/bin/bash

o=""
t=""

while getopts "ho:t:" opt; do
	case "$opt" in
		p) o="$OPTARG" 
			;;
		t) t="$OPTARG" 
			;;
		h) printf 'Inserta el contenido de un archivo html en una plantilla en json
			
USO: createtemplate.sh -o PLANTILLA -t TEXTO ARCHIVO.html 

\t-o PLANTILLA: ruta al archivo json de la plantilla resultante (por defecto mail/json/ARCHIVO.json)
\t-t TEXTO: versión en texto plano (Text, opcional)
\t-h muestra este mensaje
'
			exit
			;;
	esac
done

TMP_JSON="$(mktemp)"
trap 'rm -f "$TMP_JSON"' EXIT

shift $((OPTIND - 1))
if [[ -z "$o" ]]; then
	base_name="$(basename "$1")"
	p="mail/json/${base_name%.*}.json"
fi

jq \
	--rawfile html "$1" \
	--rawfile text "$t" \
	'
	.TemplateContent |= (
		.Html = ($html | gsub("[\r\n]"; "")) |
		.Text = $text
	)
	' "$p" > "$TMP_JSON"

mv "$TMP_JSON" "$o"
