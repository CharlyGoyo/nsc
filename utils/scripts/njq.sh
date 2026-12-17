#!/bin/bash
a=false
d=false
while getopts "adh" opt; do
	case "$opt" in 
		a)
			a=true
			;;
		d)
			d=true
			;;
		h)
			printf "JSON más amigable.
Por defecto: muestra el contenido de '.[], .data[], .parcels[] o .[0].results[]' ->
permite seleccionar clave(s) ->
copia el valor de la(s) clave(s) seleccionada(s) al portapapeles.

USO: njq [flags] < input

OPCIONES:
\t-a: Devuelve el objeto entero en lugar de un valor.
\t-d: Devuelve en resultado en vez de copiarlo.
\t-h: Muestra este mensaje.
"
			exit
			;;
	esac
done

sel=$(jq -c '(.data? // .parcels? // .[0].results? // .)[]' | fzf --multi --preview 'printf "%s" {} | jq -C .') || exit 0
$a && out=$(printf "%s\n" "$sel") 
$a || out=$(printf "%s\n" "$sel" | jq . | fzf --tac --multi | sed -nE 's/^[^:]+:[[:space:]]*(.*)/\1/p' | sed 's/,$//' | jq -r .) 

$d || echo "$out" | xclip -selection clipboard
$d && echo "$out" 
