#!/usr/bin/bash

o=""
t=""
H=""

while getopts "hH:o:t:" opt; do
	case "$opt" in
		h) printf 'Inserta el contenido de un archivo html y/o txt en una plantilla en json
			
USO: createtemplate.sh -o PLANTILLA -t ARCHIVO.txt -H ARCHIVO.html 

\t-o PLANTILLA: ruta al archivo json de la plantilla resultante (por defecto mail/json/ARCHIVO.json)
\t-t ARCHIVO.txt: versión en texto plano 
\t-H ARCHIVO.html: versión en html 
\t-h muestra este mensaje
'
			exit
			;;
		H)
			H="$OPTARG"
			;;
		o) o="$OPTARG" 
			;;
		t) t="$OPTARG" 
			;;
	esac
done

TMP_JSON="$(mktemp)"
EMPTY_FILE="$(mktemp)"
trap 'rm -f "$TMP_JSON" "$EMPTY_FILE"' EXIT

shift $((OPTIND - 1))
if [[ -z "$o" ]]; then
	if [[ -z $H ]]; then
		base_name="$(basename "$t")" 
		H="$EMPTY_FILE"
	else
		base_name="$(basename "$H")"
		t="$EMPTY_FILE"
	fi
	o="mail/json/${base_name%.*}.json"
fi

jq \
	--rawfile html "$H" \
	--rawfile text "$t" \
	'
	.TemplateContent |= (
		.Html = ($html | gsub("[\r\n]"; "")) |
		.Text = $text
	)
	' "$o" > "$TMP_JSON"

mv "$TMP_JSON" "$o"
