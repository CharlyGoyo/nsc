#!/bin/bash
a=false
c=false
while getopts "ach" opt; do
	case "$opt" in 
		a)
			a=true
			;;
		c)
			c=true
			;;
		h)
			printf "JSON más amigable.
Por defecto: muestra el contenido de '.[], .data[] o .[0].results[]' ->
permite seleccionar clave(s) ->
devuelve el valor de la(s) clave(s) seleccionada(s).

USO: njq [flags] < input

OPCIONES:
\t-a: Devuelve el objeto entero en lugar de un valor.
\t-c: Copia el resultado al portapapeles.
\t-h: Muestra este mensaje.
"
			exit
			;;
	esac
done

sel=$(jq -c '(.data? // .[0].results? // .)[]' | fzf --multi --preview 'printf "%s" {} | jq -C .') || exit 0
$a && out=$(printf "%s\n" "$sel") 
$a || out=$(printf "%s\n" "$sel" | jq . | fzf --tac --multi | sed -nE 's/^[^:]+:[[:space:]]*(.*)/\1/p' | sed 's/,$//' | jq -r .) 

$c && echo "$out" | xclip -selection clipboard
$c || echo "$out" 
