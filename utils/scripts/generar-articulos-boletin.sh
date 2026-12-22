#!/bin/bash

while getopts "h" opt; do
	case "$opt" in
		h)
			printf "Genera pages/articulos/<slug>.html y .cfg a partir de un manifest.json.

USO: utils/scripts/generar-articulos-boletin.sh MANIFEST

OPCIONES:
	-h: Muestra este mensaje.
"
			exit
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

if [[ ! -d pages/articulos ]]; then
	printf "Ejecuta este script desde la raíz de nsc/.\n" >&2
	exit 1
fi

raiz="$(pwd)"
manifest="$(realpath "$manifest")"
base="$(dirname "$manifest")"
plantilla_html="$raiz/boletines/plantillas/articulo.html"
plantilla_cfg="$raiz/boletines/plantillas/articulo.cfg"

for cmd in jq pandoc python3; do
	if ! command -v "$cmd" >/dev/null; then
		printf "Falta el comando: %s\n" "$cmd" >&2
		exit 1
	fi
done

if [[ ! -f "$plantilla_html" || ! -f "$plantilla_cfg" ]]; then
	printf "Faltan las plantillas en boletines/plantillas/.\n" >&2
	exit 1
fi

mapfile -t slugs < <(jq -r '.articulos[].slug' "$manifest")
if [[ ${#slugs[@]} -eq 0 ]]; then
	printf "El manifest no tiene artículos.\n" >&2
	exit 1
fi

declare -A vistos=()
for slug in "${slugs[@]}"; do
	if [[ -n "${vistos[$slug]}" ]]; then
		printf "Slug repetido: %s\n" "$slug" >&2
		exit 1
	fi
	vistos[$slug]=1
done

numero="$(jq -r '.numero' "$manifest")"
mes="$(jq -r '.mes' "$manifest")"
anio="$(jq -r '.anio' "$manifest")"
carpeta_r2="$(jq -r '.carpeta_r2' "$manifest")"
pdf="$(jq -r '.pdf' "$manifest")"
mes_publicado="$(printf '%s' "$mes" | tr '[:lower:]' '[:upper:]')"

for i in "${!slugs[@]}"; do
	slug="${slugs[$i]}"
	titulo="$(jq -r --argjson i "$i" '.articulos[$i].titulo' "$manifest")"
	autor="$(jq -r --argjson i "$i" '.articulos[$i].autor' "$manifest")"
	cuerpo_md="$(jq -r --argjson i "$i" '.articulos[$i].cuerpo' "$manifest")"
	imagen="$(jq -r --argjson i "$i" '.articulos[$i].imagen' "$manifest")"
	pie_imagen="$(jq -r --argjson i "$i" '.articulos[$i].pie_imagen' "$manifest")"

	ruta_md="$base/$cuerpo_md"
	ruta_imagen="$base/$imagen"
	destino_html="pages/articulos/${slug}.html"
	destino_cfg="pages/articulos/${slug}.cfg"

	if [[ ! -f "$ruta_md" ]]; then
		printf "No existe el cuerpo: %s\n" "$ruta_md" >&2
		exit 1
	fi
	if [[ ! -f "$ruta_imagen" ]]; then
		printf "No existe la imagen: %s\n" "$ruta_imagen" >&2
		exit 1
	fi
	if [[ -f "$destino_html" || -f "$destino_cfg" ]]; then
		printf "Ya existe el artículo %s.\n" "$slug" >&2
		exit 1
	fi

	cuerpo_html="$(pandoc -f markdown -t html --wrap=none "$ruta_md")"
	cuerpo_html="$(CUERPO="$cuerpo_html" python3 - <<'PY'
import os, re

html = os.environ["CUERPO"]
html = re.sub(r"<h2[^>]*>(.*?)</h2>", r'<p class="p1">\1</p>', html, flags=re.S)
html = html.replace("<p>", '<p class="p21">')
html = html.replace("<em>", "<i>").replace("</em>", "</i>")
html = re.sub(
    r'<a href="#fn\d+"[^>]*><sup>(\d+)</sup></a>',
    r"<sup>\1</sup>",
    html,
)

def notas(match):
    items = re.findall(r"<li[^>]*>\s*<p class=\"p21\">(.*?)<a [^>]*footnote-back.*?</a></p>\s*</li>", match.group(0), flags=re.S)
    if not items:
        items = re.findall(r"<li[^>]*>\s*<p>(.*?)<a [^>]*footnote-back.*?</a></p>\s*</li>", match.group(0), flags=re.S)
    return "\n".join(f'<p class="p21"><sup>{n}</sup> {texto.strip()}</p>' for n, texto in enumerate(items, 1))

html = re.sub(r'<aside id="footnotes".*?</aside>', notas, html, flags=re.S)
lineas = []
for linea in html.splitlines():
    lineas.append(("\t\t\t\t" + linea) if linea else linea)
print("\n".join(lineas))
PY
)"

	PLANTILLA="$plantilla_html" DESTINO="$destino_html" \
	titulo="$titulo" autor="$autor" slug="$slug" \
	carpeta_r2="$carpeta_r2" imagen="$imagen" pie_imagen="$pie_imagen" \
	cuerpo="$cuerpo_html" pdf="$pdf" numero="$numero" mes="$mes_publicado" anio="$anio" \
	python3 - <<'PY'
import os
from pathlib import Path

texto = Path(os.environ["PLANTILLA"]).read_text(encoding="utf-8")
for clave in ("titulo", "autor", "slug", "carpeta_r2", "imagen", "pie_imagen", "cuerpo", "pdf", "numero", "mes", "anio"):
    texto = texto.replace("{{" + clave + "}}", os.environ[clave])
Path(os.environ["DESTINO"]).write_text(texto, encoding="utf-8")
PY

	PLANTILLA="$plantilla_cfg" DESTINO="$destino_cfg" \
	titulo="$titulo" slug="$slug" \
	python3 - <<'PY'
import os
from pathlib import Path

texto = Path(os.environ["PLANTILLA"]).read_text(encoding="utf-8")
for clave in ("titulo", "slug"):
    texto = texto.replace("{{" + clave + "}}", os.environ[clave])
Path(os.environ["DESTINO"]).write_text(texto, encoding="utf-8")
PY

	printf "[+] %s\n" "$destino_html"
done
