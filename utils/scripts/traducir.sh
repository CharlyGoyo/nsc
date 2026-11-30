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

while getopts "puclahi:" opt; do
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
		a)
			p=true
			u=true
			c=true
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
\t-a        Equivale a -pucl
\t-i LANGS  Idiomas a procesar (por defecto: \"pt en fr\", ej. -i \"pt en\")
\t-h        Muestra esta ayuda y finaliza

Si no pasas archivos, usa los siguientes:
$translated_pages
"
			exit 0
			;;
	esac
done
shift $((OPTIND - 1))

if [ "$#" -gt 0 ]; then
	slugs=()
	for arg in "$@"; do
		b=$(basename "$arg")
		slugs+=("${b%.html}")
	done
else
	slugs=("${translated_pages[@]}")
fi

if $p; then
	mkdir -p po/pot
	for slug in "${slugs[@]}"; do
		html2po -P "pages/${slug}.html" "po/pot/${slug}.pot"
	done
fi

if $u; then
	for lang in $langs; do
		mkdir -p "po/$lang"
		for slug in "${slugs[@]}"; do
			if [ -f "po/$lang/${slug}.po" ]; then
				msgmerge --update --backup=none "po/$lang/${slug}.po" "po/pot/${slug}.pot"
			else
				msginit --no-translator -l "$lang" -i "po/pot/${slug}.pot" -o "po/$lang/${slug}.po"
			fi
		done
	done
fi

if $c; then
	for lang in $langs; do
		mkdir -p "pages/$lang"
		for slug in "${slugs[@]}"; do
			po2html -t "pages/${slug}.html" -i "po/$lang/${slug}.po" -o "pages/$lang/${slug}.html"
		done
	done
fi

if $l; then
	for lang in $langs; do
		for slug in "${slugs[@]}"; do
			sed -i -E \
				-e "s|(href=[\"'])/([^\"'/#?:]+)\.html(#[^\"']*)?\1|\1/${lang}/\2.html\3\1|g" \
				-e "s|(href=[\"'])/([^\"'/#?:]+)(#[^\"']*)?\1|\1/${lang}/\2\3\1|g" \
				-e "s|(href=[\"'])/${lang}/${lang}/|\1/${lang}/|g" \
				"pages/$lang/${slug}.html"
		done
	done
fi
