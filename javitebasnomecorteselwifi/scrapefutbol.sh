#!/bin/sh
curl -s "https://futbolenlatele.com/" | \
	xmllint --html --xpath '
//div[contains(concat(" ", normalize-space(@class), " "), " partidos ")]
/div[count(preceding-sibling::a) = 1
and contains(concat(" ", normalize-space(@class), " "), " div_partido ")
and contains(concat(" ", normalize-space(@class), " "), " important ")
and .//a[normalize-space() = "Primera"]]
//div[contains(concat(" ", normalize-space(@class), " "), " div_hora ")]/text()
' - 2>/dev/null | xargs -I{} date -d "{} 15 minutes ago" +%H:%M
