#!/bin/bash

# set -e

langs="pt en fr"

# Páginas que se traducen:
translated_pages=(
	angeles-de-la-guarda
	capitulos
	como-ayudar
	contacto
	donaciones
	index
	informacion-practica
	inscripcion
	peregrinacion
	que-llevar
	ruta-familias
	sacerdotes
	voluntariado
)

p=false
u=false
c=false
l=false

while getopts "puclhi:" opt; do
	case "$opt" in
		p) 
			p=true 
			;;
		u) 
			u=true
			;;
		c) 
			c=true
			;;
		l) 
			l=true 
			;;
		i) 
			langs="$OPTARG" 
			;;
		h) 
			printf "Gestiona el flujo de traducción (/po/*) y compila a pages/[idioma]

USO: traducir.sh [opciones] [archivos]

OPCIONES:
\t-p        Actualiza las plantillas .pot desde pages/[slug].html
\t-u        Actualiza los .po por idioma a partir de los .pot
\t-c        Compila las traducciones a pages/[idioma]/
\t-l        Arregla los enlaces internos en pages/[idioma]/*.html tras compilar
\t-i LANGS  Idiomas a procesar (por defecto: \"pt en fr\", ej. -i \"pt en\")
\t-h        Muestra esta ayuda y finaliza

Si no pasas p|u|c|l, por defecto se activan todas
Si no pasas archivos, usa los siguientes:
%s
" "${translated_pages[*]}"
			exit 0
			;;
	esac
done

shift $((OPTIND - 1))

if ! $p && ! $u && ! $c && ! $l; then
	p=true
	u=true
	c=true
	l=true
fi

if [ "$#" -gt 0 ]; then
	slugs=()
	for arg in "$@"; do
		b=$(basename "$arg")
		slugs+=("${b%.html}")
	done
else
	slugs=("${translated_pages[@]}")
fi

for slug in "${slugs[@]}"; do
	$p && html2po -P "pages/${slug}.html" "po/pot/${slug}.pot"
	for lang in $langs; do
		if $u; then
			if [ -f "po/$lang/${slug}.po" ]; then
				msgmerge --update --backup=none "po/$lang/${slug}.po" "po/pot/${slug}.pot"
			else
				msginit --no-translator -l "$lang" -i "po/pot/${slug}.pot" -o "po/$lang/${slug}.po"
			fi
		fi
		$c && po2html -t "pages/${slug}.html" -i "po/$lang/${slug}.po" -o "pages/$lang/${slug}.html"
		$l && sed -i -E \
			-e "s|(href=[\"'])/([^\"'/#?:]+)\.html(#[^\"']*)?\1|\1/${lang}/\2.html\3\1|g" \
			-e "s|(href=[\"'])/([^\"'/#?:]+)(#[^\"']*)?\1|\1/${lang}/\2\3\1|g" \
			-e "s|(href=[\"'])/${lang}/${lang}/|\1/${lang}/|g" \
			"pages/$lang/${slug}.html"
	done
done
