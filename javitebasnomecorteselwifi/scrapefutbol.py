from datetime import datetime, timedelta
from zoneinfo import ZoneInfo
import re
import urllib.request
from bs4 import BeautifulSoup

TZ = ZoneInfo("Europe/Madrid")
DAYS = {"lunes": 0, "martes": 1, "miércoles": 2, "miercoles": 2, "jueves": 3, "viernes": 4, "sabado": 5, "domingo": 6}
MONTHS = {
    "enero": 1, "febrero": 2, "marzo": 3, "abril": 4, "mayo": 5, "junio": 6,
    "julio": 7, "agosto": 8, "septiembre": 9, "octubre": 10, "noviembre": 11, "diciembre": 12,
}

html = urllib.request.urlopen("https://futbolenlatele.com/", timeout=15).read().decode("utf-8", errors="replace")
soup = BeautifulSoup(html, "html.parser")
container = soup.find("div", class_=lambda c: c and "partidos" in c.split())

today = datetime.now(TZ).date()
monday = today - timedelta(days=today.weekday())
day_index = -1
done = False

for el in container.find_all(["a", "div"], recursive=False):
    if el.name == "a":
        if el.name == "a":
            if done:
                break
            day_index += 1
            if day_index > 6:
                break
            if day_index == 6:
                done = True
    elif el.name == "div" and day_index >= 0:
        classes = el.get("class") or []
        if "div_partido" in classes and "important" in classes:
            if any(a.get_text(strip=True) == "Primera" for a in el.find_all("a")):
                hora_el = el.find("div", class_=lambda c: c and "div_hora" in (c.split() if isinstance(c, str) else c))
                m = re.search(r"\b([01]?\d|2[0-3]):([0-5]\d)\b", hora_el.get_text() if hora_el else "")
                if m:
                    day_date = monday + timedelta(days=day_index)
                    dt = datetime(
                        day_date.year, day_date.month, day_date.day,
                        int(m.group(1)), int(m.group(2)), tzinfo=TZ,
                    )
                    print(int(dt.timestamp()))
