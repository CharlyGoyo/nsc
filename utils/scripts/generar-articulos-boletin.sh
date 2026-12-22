#!/bin/bash

# NB. Este .sh es falso bash, porque es python disfrazado. Para que siga la lógica del resto, hace falta cambiar las plantillas de los otros articulos.

while getopts "h" opt; do
	case "$opt" in
		h)
			printf "Genera los artículos y la ficha del número a partir de un manifest.json.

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

if [[ ! -d pages/articulos || ! -d pages/boletines ]]; then
	printf "Ejecuta este script desde la raíz de nsc/.\n" >&2
	exit 1
fi

raiz="$(pwd)"
manifest="$(realpath "$manifest")"
base="$(dirname "$manifest")"
plantilla_html="$raiz/boletines/plantillas/articulo.html"
plantilla_cfg="$raiz/boletines/plantillas/articulo.cfg"
plantilla_ficha_html="$raiz/boletines/plantillas/ficha.html"
plantilla_ficha_cfg="$raiz/boletines/plantillas/ficha.cfg"
plantilla_ficha_articulo="$raiz/boletines/plantillas/ficha-articulo.html"

for cmd in jq pandoc python3; do
	if ! command -v "$cmd" >/dev/null; then
		printf "Falta el comando: %s\n" "$cmd" >&2
		exit 1
	fi
done

if [[ ! -f "$plantilla_html" || ! -f "$plantilla_cfg" || ! -f "$plantilla_ficha_html" || ! -f "$plantilla_ficha_cfg" || ! -f "$plantilla_ficha_articulo" ]]; then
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
portada="$(jq -r '.portada' "$manifest")"
mes_publicado="$(printf '%s' "$mes" | tr '[:lower:]' '[:upper:]')"
destino_ficha_html="pages/boletines/1/laudate-${numero}.html"
destino_ficha_cfg="pages/boletines/1/laudate-${numero}.cfg"

if [[ ! -f "$base/$pdf" ]]; then
	printf "No existe el PDF: %s\n" "$base/$pdf" >&2
	exit 1
fi
if [[ ! -f "$base/$portada" ]]; then
	printf "No existe la portada: %s\n" "$base/$portada" >&2
	exit 1
fi
if [[ -f "$destino_ficha_html" || -f "$destino_ficha_cfg" ]]; then
	printf "Ya existe la ficha laudate-%s.\n" "$numero" >&2
	exit 1
fi
if compgen -G "pages/boletines/*/laudate-${numero}.cfg" >/dev/null; then
	printf "Ya existe la ficha laudate-%s.\n" "$numero" >&2
	exit 1
fi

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

mkdir -p pages/boletines/1

MANIFEST="$manifest" \
PLANTILLA_FICHA="$plantilla_ficha_html" \
PLANTILLA_ARTICULO="$plantilla_ficha_articulo" \
DESTINO="$destino_ficha_html" \
python3 - <<'PY'
import json
import os
from pathlib import Path

manifest = json.loads(Path(os.environ["MANIFEST"]).read_text(encoding="utf-8"))
plantilla_articulo = Path(os.environ["PLANTILLA_ARTICULO"]).read_text(encoding="utf-8")
bloques = []
for articulo in manifest["articulos"]:
    bloque = plantilla_articulo
    for clave in ("slug", "titulo", "autor"):
        bloque = bloque.replace("{{" + clave + "}}", str(articulo[clave]))
    bloques.append(bloque.rstrip("\n"))

texto = Path(os.environ["PLANTILLA_FICHA"]).read_text(encoding="utf-8")
valores = {
    "carpeta_r2": manifest["carpeta_r2"],
    "pdf": manifest["pdf"],
    "portada": manifest["portada"],
    "numero": manifest["numero"],
    "mes": manifest["mes"],
    "anio": manifest["anio"],
    "articulos": "\n".join(bloques),
}
for clave, valor in valores.items():
    texto = texto.replace("{{" + clave + "}}", str(valor))
Path(os.environ["DESTINO"]).write_text(texto, encoding="utf-8")
PY

PLANTILLA="$plantilla_ficha_cfg" DESTINO="$destino_ficha_cfg" numero="$numero" \
python3 - <<'PY'
import os
from pathlib import Path

texto = Path(os.environ["PLANTILLA"]).read_text(encoding="utf-8")
texto = texto.replace("{{numero}}", os.environ["numero"])
Path(os.environ["DESTINO"]).write_text(texto, encoding="utf-8")
PY

printf "[+] %s\n" "$destino_ficha_html"
