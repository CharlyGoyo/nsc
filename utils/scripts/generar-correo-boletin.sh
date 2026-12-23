#!/bin/bash

out_dir="mail"

while getopts "ho:" opt; do
	case "$opt" in
		h)
			printf "Genera el correo del boletín (HTML, TXT y JSON de plantilla SES) a partir de un manifest.json.

USO: utils/scripts/generar-correo-boletin.sh [-o DIR] MANIFEST

OPCIONES:
	-o DIR: Directorio base de salida (por defecto: mail).
	-h: Muestra este mensaje.
"
			exit
			;;
		o)
			out_dir="$OPTARG"
			;;
		*)
			exit 1
			;;
	esac
done

shift $((OPTIND - 1))
manifest="$1"

if [[ -z "$manifest" ]]; then
	printf "Falta la ruta al manifest.\n" >&2
	exit 1
fi

if [[ ! -f "$manifest" ]]; then
	printf "No existe el manifest: %s\n" "$manifest" >&2
	exit 1
fi

if [[ ! -d boletines/plantillas/correo ]]; then
	printf "Ejecuta este script desde la raíz de nsc/.\n" >&2
	exit 1
fi

for cmd in jq pandoc python3; do
	if ! command -v "$cmd" >/dev/null; then
		printf "Falta el comando: %s\n" "$cmd" >&2
		exit 1
	fi
done

raiz="$(pwd)"
manifest="$(realpath "$manifest")"
base="$(dirname "$manifest")"
plantillas="$raiz/boletines/plantillas/correo"

plantilla_html="$plantillas/boletin.html"
plantilla_art_izq="$plantillas/articulo-izq.html"
plantilla_art_der="$plantillas/articulo-der.html"
plantilla_txt="$plantillas/boletin.txt"
plantilla_art_txt="$plantillas/articulo.txt"

for f in "$plantilla_html" "$plantilla_art_izq" "$plantilla_art_der" "$plantilla_txt" "$plantilla_art_txt"; do
	if [[ ! -f "$f" ]]; then
		printf "Falta la plantilla: %s\n" "$f" >&2
		exit 1
	fi
done

# Validar campos obligatorios del manifest
jq -e '
	def nonempty: (type == "string" and (gsub("^\\s+|\\s+$"; "") | length > 0)) or (type == "number");
	(.numero | nonempty) and
	(.asunto | nonempty) and
	(.carpeta_r2 | nonempty) and
	(.pdf | nonempty) and
	(.editorial | nonempty) and
	(.editorial_autor | nonempty) and
	(.editorial_cargo | nonempty) and
	(.articulos | type == "array" and length > 0) and
	(.articulos | all(
		(.slug | nonempty) and
		(.titulo | nonempty) and
		(.autor | nonempty) and
		(.imagen_correo | nonempty)
	))
' "$manifest" >/dev/null || {
	printf "El manifest no tiene todos los campos obligatorios válidos.\n" >&2
	exit 1
}

numero="$(jq -r '.numero' "$manifest")"
editorial_rel="$(jq -r '.editorial' "$manifest")"
pdf_rel="$(jq -r '.pdf' "$manifest")"

ruta_editorial="$base/$editorial_rel"
ruta_pdf="$base/$pdf_rel"

if [[ ! -f "$ruta_editorial" ]]; then
	printf "No existe el editorial: %s\n" "$ruta_editorial" >&2
	exit 1
fi
if [[ ! -f "$ruta_pdf" ]]; then
	printf "No existe el PDF: %s\n" "$ruta_pdf" >&2
	exit 1
fi

mapfile -t imagenes_correo < <(jq -r '.articulos[].imagen_correo' "$manifest")
for img in "${imagenes_correo[@]}"; do
	if [[ ! -f "$base/$img" ]]; then
		printf "No existe la imagen de correo: %s\n" "$base/$img" >&2
		exit 1
	fi
done

editorial_html_raw="$(pandoc -f markdown -t html --wrap=none "$ruta_editorial")"
editorial_txt_raw="$(pandoc -f markdown -t plain --wrap=none "$ruta_editorial")"

mkdir -p "$out_dir/html" "$out_dir/txt" "$out_dir/json"

destino_html="$out_dir/html/boletin-${numero}.html"
destino_txt="$out_dir/txt/boletin-${numero}.txt"
destino_json="$out_dir/json/boletin-${numero}.json"

MANIFEST="$manifest" \
PLANTILLA_HTML="$plantilla_html" \
PLANTILLA_ART_IZQ="$plantilla_art_izq" \
PLANTILLA_ART_DER="$plantilla_art_der" \
PLANTILLA_TXT="$plantilla_txt" \
PLANTILLA_ART_TXT="$plantilla_art_txt" \
EDITORIAL_HTML="$editorial_html_raw" \
EDITORIAL_TXT="$editorial_txt_raw" \
DESTINO_HTML="$destino_html" \
DESTINO_TXT="$destino_txt" \
DESTINO_JSON="$destino_json" \
python3 - <<'PY'
import html
import json
import os
import re
from pathlib import Path
from urllib.parse import quote

LINK_STYLE = 'target="_blank" rel="noopener noreferrer" style="color:#bc221d;text-decoration:none;"'


def style_anchor(match: re.Match[str]) -> str:
    attrs = match.group(1)
    attrs = re.sub(r'\s+target="[^"]*"', "", attrs)
    attrs = re.sub(r'\s+rel="[^"]*"', "", attrs)
    attrs = re.sub(r'\s+style="[^"]*"', "", attrs)
    return f"<a{attrs} {LINK_STYLE}>"


def format_editorial_html(raw: str) -> str:
    content = raw.strip()
    content = re.sub(r"<a([^>]*)>", style_anchor, content)
    content = content.replace("<p>", '<p style="margin:0 0 12px;">')
    idx = content.rfind('<p style="margin:0 0 12px;">')
    if idx != -1:
        content = (
            content[:idx]
            + '<p style="margin:0 0 15px;">'
            + content[idx + len('<p style="margin:0 0 12px;">'):]
        )
    lines = []
    for line in content.splitlines():
        lines.append(("            " + line) if line else line)
    return "\n".join(lines)


def render(template: str, values: dict[str, str]) -> str:
    out = template
    for key, val in values.items():
        out = out.replace("{{" + key + "}}", val)
    return out


manifest = json.loads(Path(os.environ["MANIFEST"]).read_text(encoding="utf-8"))
plantilla_html = Path(os.environ["PLANTILLA_HTML"]).read_text(encoding="utf-8")
plantilla_art_izq = Path(os.environ["PLANTILLA_ART_IZQ"]).read_text(encoding="utf-8")
plantilla_art_der = Path(os.environ["PLANTILLA_ART_DER"]).read_text(encoding="utf-8")
plantilla_txt = Path(os.environ["PLANTILLA_TXT"]).read_text(encoding="utf-8")
plantilla_art_txt = Path(os.environ["PLANTILLA_ART_TXT"]).read_text(encoding="utf-8")

numero = str(manifest["numero"])
asunto = str(manifest["asunto"])
carpeta_r2 = str(manifest["carpeta_r2"]).strip("/")
pdf_quoted = quote(str(manifest["pdf"]), safe="")
editorial_autor = str(manifest["editorial_autor"])
editorial_cargo = str(manifest["editorial_cargo"])

editorial_html = format_editorial_html(os.environ["EDITORIAL_HTML"])
editorial_txt = os.environ["EDITORIAL_TXT"].strip()

articulos_html_blocks = []
articulos_txt_blocks = []

for i, art in enumerate(manifest["articulos"]):
    tpl_html = plantilla_art_izq if i % 2 == 0 else plantilla_art_der
    slug = str(art["slug"])
    titulo = str(art["titulo"])
    autor = str(art["autor"])
    imagen_quoted = quote(str(art["imagen_correo"]), safe="")

    articulos_html_blocks.append(
        render(
            tpl_html,
            {
                "carpeta_r2": carpeta_r2,
                "imagen_correo": imagen_quoted,
                "titulo": html.escape(titulo, quote=False),
                "autor": html.escape(autor, quote=False),
                "slug": slug,
            },
        ).rstrip("\n")
    )
    articulos_txt_blocks.append(
        render(
            plantilla_art_txt,
            {
                "titulo": titulo,
                "autor": autor,
                "slug": slug,
            },
        ).rstrip("\n")
    )

html_out = render(
    plantilla_html,
    {
        "numero": numero,
        "asunto": html.escape(asunto, quote=False),
        "carpeta_r2": carpeta_r2,
        "pdf": pdf_quoted,
        "editorial": editorial_html,
        "editorial_autor": html.escape(editorial_autor, quote=False),
        "editorial_cargo": html.escape(editorial_cargo, quote=False),
        "articulos": "\n".join(articulos_html_blocks),
    },
)

txt_out = render(
    plantilla_txt,
    {
        "numero": numero,
        "asunto": asunto,
        "carpeta_r2": carpeta_r2,
        "pdf": pdf_quoted,
        "editorial": editorial_txt,
        "editorial_autor": editorial_autor,
        "editorial_cargo": editorial_cargo,
        "articulos": "\n\n".join(articulos_txt_blocks),
    },
)

ses_json = {
    "TemplateName": f"boletin_{numero}",
    "TemplateContent": {
        "Subject": asunto,
        "Text": txt_out,
        "Html": html_out.replace("\r", "").replace("\n", ""),
    },
}

Path(os.environ["DESTINO_HTML"]).write_text(html_out, encoding="utf-8")
Path(os.environ["DESTINO_TXT"]).write_text(txt_out, encoding="utf-8")
Path(os.environ["DESTINO_JSON"]).write_text(
    json.dumps(ses_json, ensure_ascii=False, indent=2) + "\n",
    encoding="utf-8",
)
PY

printf "[+] %s\n" "$destino_html"
printf "[+] %s\n" "$destino_txt"
printf "[+] %s\n" "$destino_json"
