# Implementierungsplan: Desktop-App im Design der iPhone-App

Stand: 26.12.2026. Geprüft gegen `agent/stand` (71dca46): Handbuch in `docs/ui`, Bilder in `docs/images/screens` und Code in `app/src`. Die laufende App habe ich nicht bedient.

Ziel: Wer die iPhone-App kennt, findet sich am Desktop sofort zurecht, und umgekehrt. Keine Funktion fällt weg. Neu dazu kommen die Tageswerte.

## 1. Was in diesem Ordner liegt

`png/hell` und `png/dunkel`: alle Screens als Bild, 1440 px breit, 32 bis 36 schmaler. `html`: dieselben Screens zum Anklicken, Einstieg `html/01-aktivitaeten-monat-hell.html`. Alle Werte sind Beispieldaten, die Fotos sind Platzhalter.

| Nr. | Screen | Heute |
|---|---|---|
| 01 | Aktivitäten Monat, Startseite | Dashboard |
| 02 | Aktivitäten Woche | neu |
| 03 | Aktivitäten Tag | neu |
| 04 | Aktivitäten Jahr | Teile von Dashboard und Aktivitätsliste |
| 05 | Aktivitäten Liste | All, Runs, Rides, Walks |
| 06 | Aktivität, Überblick | Detail: General |
| 07 | Aktivität, Auswertung | Detail: Statistics, Effect, Heart rate zones |
| 08 bis 10 | Tageswerte Tag, Woche, Monat | **fehlt** |
| 11 | Ziele | Goals |
| 12 | Training | Training |
| 13 | Strecken | Segments |
| 14 | Fitness | Health data |
| 15 | Verbindungen | Dialog Sync |
| 16 | Einstellungen | Dialoge User und Settings |
| 17 bis 19 | Heatmap, Galerie, Vergleichen | gleichnamige Seiten |
| 20 | Tageswerte ohne iPhone | Zustand von 08 |
| 21 | Aktivität, Karte | Detail: Map. `21b` nach Tempo gefärbt |
| 22 | Aktivität, Kilometer | Detail: Splits. `22b` beim Korrigieren |
| 23 | Aktivität, Abschnitte | Detail: Segments. `23b` markiert einen neuen |
| 24 | Aktivität, Teilen | Detail: Social share |
| 25 | Aktivität, Bearbeiten | Detail: Edit |
| 26 | Aktivität, Korrigieren | Detail: Fix data. `26b` Herzfrequenz |
| 27 | Dialog Filter | Filter activities |
| 28 | Dialog Neuer Trainingsplan | New training plan, Schritte `28`, `28b`, `28c` |
| 29 | Dialog Neuer Trainingsplan, Hinweise | Hinweise über der Vorschau |
| 30 | Dialog Zusammenfassungen (KI) | Settings: AI summary |
| 31 | Dialog Speicher und Fotogröße | Settings: Storage |
| 32 | Eingeklappte Seitenleiste, 1280 px | wie heute mit ⌘B |
| 33 bis 36 | Schmales Fenster, 960 px: Monat, Liste, Aktivität, Tageswerte | – |

## 2. Analyse: Warum die beiden Apps heute nicht wie eine wirken

| | iPhone | Desktop heute |
|---|---|---|
| Einstieg | Kalender des Monats | Fotos, darunter eine lange Seite mit neun Bereichen |
| Gliederung | nach Zeitraum: Tag, Woche, Monat | nach Sportart: All, Runs, Rides, Walks |
| Kalender | einer, Kreise nach Distanz | drei verschiedene: 4 Wochen nach Zeit, 52 Wochen als Quadrate, Trainingswochen |
| Aktivität in der Liste | Karte mit Sportsymbol, Distanz rechts | Tabellenzeile oder Eintrag im Feed |
| Aktivität im Detail | eine Seite, „Auswertung“ als zweite | eigenes Fenster mit zehn Reitern |
| Geräte und Konten | Seite „Verbindungen“ | Dialog „Sync“ |
| Eigene Angaben | eine Seite „Einstellungen“ | zwei Dialoge |
| Bewertung im Training | Zeichen und Farbe | nur farbiger Text |
| Namen | Strecken, Tageswerte | Segments; „Health data“ zeigt Fitness, keine Gesundheitswerte |

Farben, Schrift und Symbole sind schon weitgehend gleich. Der Unterschied liegt in Aufbau und Wegen.

## 3. Grundsätze

1. **Gleiche Namen, Symbole und Reihenfolge** wie die Navileiste und „Mehr“ auf dem iPhone. Was nur der Desktop hat, steht in einer eigenen Gruppe „Auswerten“.
2. **Gleicher Umschalter** oben links: Tag, Woche, Monat. Bei Aktivitäten hängt der Desktop **Jahr** und **Liste** an.
3. **Gleiche Karten.** Der Desktop stellt sie nebeneinander statt untereinander: links der Zeitraum, in der Mitte der Inhalt, rechts die Zusatzinfos.
4. **Mehr Platz heißt weniger Klicks.** Was auf dem iPhone ein eigener Screen ist, steht am Desktop oft daneben, etwa Trend und Erklärung neben dem Monat.
5. **Eingabeblätter werden Dialoge** mit demselben Inhalt.
6. **Startseite** ist Aktivitäten Monat, wie auf dem iPhone.

**Navigation:** Aktivitäten, Tageswerte, Verbindungen · Planen: Ziele, Training, Strecken · Auswerten: Fitness, Heatmap, Galerie, Vergleichen · unten: Suchen, Einstellungen, Stand des Abgleichs.

**Fenstergrößen** (heute: Start mit 1280 × 800, mindestens 960 × 600; das bleibt):

| Breite des Inhalts neben der Leiste | Aufbau | Beispiel |
|---|---|---|
| ab 1200 px | drei Spalten | Fenster 1440 mit offener oder 1280 mit eingeklappter Leiste (32) |
| darunter | zwei Spalten | Fenster 960 mit eingeklappter Leiste (33 bis 36) |

- **Dritte Spalte:** Bei zwei Spalten rutscht sie unter die linke (33, 35), beim Monat der Tageswerte unter die mittlere (36), damit die Erklärung beim Trend bleibt.
- **Seitenleiste:** offen 232 px, eingeklappt 72 px mit Symbolen und Beschriftung beim Darüberfahren. Unter 1200 px Fensterbreite klappt sie von selbst ein. Öffnest du sie dort, liegt sie über dem Inhalt. Deine Wahl bei breitem Fenster bleibt gespeichert. Im Startfenster von 1280 px ist sie beim ersten Start eingeklappt.
- **Liste (34):** Die Detailleiste ist bei zwei Spalten verborgen. Der Knopf rechts neben „Filter“ legt sie über die Tabelle.
- **Reiter der Aktivität** passen auch bei 960 px in eine Zeile. Auf Englisch und Französisch prüfen; wird es zu eng, scrollt die Zeile.
- **Spalten mit eigener Bedienung** (24, 25, 26) stehen bei zwei Spalten so: Vorschau, Formular oder Karte links, alles andere rechts.

## 4. Wo jede vorhandene Funktion bleibt

Diese Liste ist die Abnahme: Eine Phase ist erst fertig, wenn ihre Zeilen stimmen.

### Dashboard

| Heute | Künftig |
|---|---|
| Letzte Fotos | 01, obere Reihe, seitlich scrollbar |
| Vier Wochen zurück und vor, Datumsfeld, „Back to today“ | Pfeile am Kalender in 01 bis 04; Klick auf den Monatsnamen öffnet die Datumswahl mit „Heute“ |
| Ziele als Chips | 01 und 02: erreichte Ziele und „Offene Ziele“; alle Angaben in 11 |
| Trainingswoche | 01 und 02, „Training diese Woche“ |
| Aktivitäten der letzten 4 Wochen | Summen unter dem Kalender, Schnitt der 4 Wochen rechts |
| Fitness und Form | 01, 02 und 04 rechts oben, führen zu 14 |
| Trainingskalender | Kalender in 01, Ringe und Zeichen für Einheiten bleiben. **Neu:** Kreisgröße nach Distanz wie auf dem iPhone, bisher nach Zeit |
| Umfang, Distanz/Zeit/Höhenmeter, Wochen/Monate | 04 |
| Feed mit Karte, Fotos, Kommentar, „Show more“ | 01 Mitte |
| Statistik je Sportart: 4 Wochen, Rekorde, dieses Jahr, gesamt | 01, 02 und 04 rechts |

### Aktivitäten

| Heute | Künftig |
|---|---|
| All, Runs, Rides, Walks | Auswahl oben rechts in 01 bis 05, gilt für alle Ansichten |
| Infokarten, Tabelle, Sortieren, Spaltenwahl, Seiten | 05. Spalten je Sportart wie bisher |
| 52-Wochen-Kalender | 04 |
| Suche mit `10km`, `>21`, `5-10km` | 05; „Suchen“ und ⌘F öffnen 05 mit dem Cursor im Suchfeld |
| Filter für Datum, Distanz, Dauer, Höhenmeter; Labels; Reset | 05. Infokarten und 04 folgen dem Filter weiterhin |
| Detailleiste, ein- und ausblendbar | 05 rechts |
| Strecke als Bild sichern, Link zu Garmin Connect | 05 und 06, auf der Karte und bei „Synchronisiert mit“ |
| Menü der Zeile: öffnen, neu einlesen, zu Garmin hochladen, löschen | 05, Punkte am Zeilenende; zusätzlich in 06 |

### Detailfenster

Ein Klick öffnet die Aktivität im selben Fenster, ein Doppelklick im eigenen. Aufbau und Reiter sind in beiden dieselben wie in 06.

| Heute | Künftig |
|---|---|
| General | Überblick (06), in der Reihenfolge des iPhones |
| Fotos, Videos, Zusammenfassung, Kommentar | 06 Mitte |
| Statistics, Effect, Heart rate zones | **ein** Reiter „Auswertung“ (07) mit gemeinsamer Achse; weitere Kurven wie Leistung und Schrittfrequenz darunter |
| Map mit Färbung, Marken, Liste der Kilometer, Diagrammen | 21. **Neu:** auch nach Höhe gefärbt, wie auf dem iPhone. Die gewählten Knöpfe bleiben gespeichert |
| Splits mit Korrektur | 22. Die Spalte Geschwindigkeit (km/h) ist nicht gezeichnet; sie bleibt beim Radfahren statt des Tempos |
| Segments, neuen Abschnitt markieren | 23, 23b. Mindestlänge 100 m bleibt; darunter ist „Speichern“ aus, mit Begründung |
| Social share | 24, alle Einstellungen in zwei Spalten neben der Vorschau. Das Bild sieht in Hell und Dunkel gleich aus |
| Edit | 25. **Neu:** neu einlesen, zu Garmin hochladen und löschen auch hier, nicht nur in der Liste |
| Fix data | 26, 26b. Ablauf und Berechnung unverändert. Schritte sehen aus wie 26b |

### Übrige Seiten

| Heute | Künftig |
|---|---|
| Health data: Zeitraum, Kennzahlen, VO2max, Form, Verlauf, Puls je Aktivität, Zeit in Zonen | 14 „Fitness“. „Zeit in Zonen“ ist nicht gezeichnet und steht unter „Durchschnittspuls je Aktivität“ |
| Goals mit Archiv | 11, „Archivierte zeigen“ |
| Training: mehrere Pläne, Anpassen, Archiv, Erklärung durch die KI, Notizen je Einheit | 12. Mehrere Pläne: Zeile über dem Plan. Neuer Plan: 28, mit Hinweisen 29. Klick auf eine Einheit öffnet sie als Dialog wie auf dem iPhone (Screen 25 und 26) |
| Segments: Liste, Rangliste, umbenennen, vergleichen, löschen | 13, Liste und Abschnitt nebeneinander |
| Heat map, Gallery, Compare | 17 bis 19, nur neuer Rahmen. Inhalt und Filter bleiben, auch die nicht gezeichneten Teile (Kilometer, Effekt und Zonen im Vergleich; Vollbild und Diashow in der Galerie) |
| Sync: Garmin, Ordner, Dateien, iPhone, Warten auf eine Strecke | 15 |
| User: Angaben, Zonen, Schuhe, Räder | 16 |
| Settings: Sprache, Aussehen, Fotos, Ortsnamen, Felder der Detailleiste, KI, Speicher | 16 |
| Menü, Tastenkürzel, einklappbare Seitenleiste (⌘B) | bleiben. ⇧⌘D öffnet 01, ⇧⌘H Fitness, ⌘O Verbindungen. Neu: Tageswerte, Vorschlag ⇧⌘V |

## 5. Tageswerte am Desktop

- **Woher:** Der Desktop hat keinen Zugang zu Apple Health. Die Werte kommen vom iPhone, im selben WLAN, über die vorhandene Kopplung.
- **Was:** je Tag Schritte, gesamt und je Stunde, Schlaf, Ruhepuls, HRV, Gewicht, VO2max.
- **Tag (08)** mit Tagesverlauf und üblichem Bereich, **Woche (09)**, **Monat (10)** mit Trend und Erklärung daneben. „Werte erklärt“ öffnet in 08 und 09 dieselbe Erklärung als Seitenleiste.
- **Ohne iPhone:** Zustand 20. Die Seite bleibt sichtbar, damit man weiß, dass es sie gibt.
- **iPhone länger nicht da:** Die alten Werte bleiben stehen, oben steht der Stand („Von deinem iPhone · vor 3 Tagen“).
- **Nur lesen:** Am Desktop lässt sich nichts ändern.
- **Datenschutz:** Schlaf und Gewicht sind Gesundheitsdaten. Das iPhone schickt sie erst nach Zustimmung. Sie liegen nur in `~/RunningData`, gehen an keinen Dienst und werden der KI nicht mitgegeben. In 16 kommt „Tageswerte löschen“ dazu; das ist noch nicht gezeichnet.

## 6. Phasen

Jeder nummerierte Schritt ist ein eigener Commit im Sinn von `scope-lock`.

### Phase D1: Rahmen

1. Seitenleiste mit neuen Gruppen, Namen und Symbolen (`app-sidebar.tsx`). Alle Seiten bleiben zunächst, wie sie sind. „Dashboard“ heißt „Aktivitäten“. Die Einträge je Sportart bleiben bis Phase D2.
2. Seitenkopf, Umschalter und Auswahlknöpfe als Bausteine in `components`.
3. Karten: Radien, Abstände und Schriftgrößen aus Abschnitt 4 des iPhone-Plans.
4. Menü (`menu.rs`) und Tastenkürzel anpassen.
5. Eingeklappte Leiste (32) und die zwei Fensterbreiten als Regel im Rahmen, damit jede Seite sie bekommt.
6. Dialog als Baustein: Titel, Schließen, Inhalt, Knöpfe. Escape schließt, der Fokus bleibt im Dialog.
7. Texte in Deutsch, dazu Französisch, wenn Phase 8b schon da ist.

**Fertig, wenn** jede heutige Seite über die neue Leiste und über ihr Kürzel erreichbar ist.

### Phase D2: Aktivitäten (01 bis 05)

1. Kalender, Tagesband und Wochenbalken als Bausteine. Sie zählen wie auf dem iPhone: Woche ab Montag, Kreis nach Distanz.
2. Monat, danach Woche und Tag. Das Dashboard bleibt so lange daneben erreichbar.
3. Jahr: 52-Wochen-Kalender, Umfang und Summen umziehen.
4. Liste: vorhandene Tabelle, Suche, Filter (27) und Detailleiste im neuen Rahmen. Im Filter neu: vier Zeiträume zum Anklicken und die Zahl der Treffer im Knopf. Danach entfallen die Einträge je Sportart.
5. „Neu“ wie auf dem iPhone: seit dem letzten Öffnen dazugekommen.
6. Dashboard entfernen, wenn jede Zeile der Tabelle in Abschnitt 4 abgehakt ist.

**Tests:** Summen in Tag, Woche, Monat, Jahr und Liste gleich; Filter wirkt überall; Jahreswechsel; andere Sportarten.

**Fertig, wenn** iPhone und Desktop für denselben Monat dieselben Zahlen zeigen.

### Phase D3: Tageswerte (08 bis 10 und 20)

Kann vor D2 beginnen. Braucht am iPhone Phase 14.

1. **ADR vorschlagen** (`/adr`): Tageswerte vom iPhone, Zustimmung, Speicherort, Löschen. ADR-0009 (vorgeschlagen) nennt den heutigen Umfang der Verbindung und muss erweitert werden.
2. **Neue Migration** am Ende von `MIGRATIONS` (ADR-0002): eine Tabelle je Tag, dazu Schritte je Stunde. Vorher muss die doppelte Migration 67 gelöst sein (iPhone-Plan, Abschnitt 2).
3. **Endpunkt** `PUT /v1/daily-values` in `iphone/server.rs`, nur für gekoppelte Geräte wie die übrigen. Ein erneut geschickter Tag ersetzt den alten.
4. **Berechnung** in Rust nach denselben Regeln wie Phase 3d: üblicher Bereich, Alltag und Training, Trends, Veränderung zum Vormonat. Gemeinsame Beispieldateien für Rust und Dart, damit beide dasselbe ergeben.
5. **Seiten** Monat, Woche, Tag, Trend, Erklärung, Zustand ohne iPhone.
6. **Ziele für Schritte** (iPhone-Plan, Phase 10) rechnen mit diesen Daten.
7. **Löschen:** in Einstellungen, außerdem auf Wunsch beim Trennen des iPhones.

**Tests:** Endpunkt ohne Kopplung abgelehnt, Tag doppelt geschickt, Zeitumstellung, Lücken, weniger als 14 Messwerte, Löschen.

**Fertig, wenn** ein Tag am Desktop dieselben Zahlen und dieselbe Lage im üblichen Bereich zeigt wie auf dem iPhone.

### Phase D4: Aktivität (06 und 07)

1. Aktivität als Seite im Hauptfenster; das eigene Fenster nutzt dieselbe Ansicht. Danach Überblick umordnen, „Synchronisiert mit“ ergänzen.
2. Auswertung: drei Reiter zusammenlegen, gemeinsame Achse mit verschiebbarer Linie.
3. Karte (21) und Kilometer (22).
4. Abschnitte (23) mit dem Ablauf zum Markieren.
5. Bearbeiten (25), danach Korrigieren (26).
6. Teilen (24).

**Fertig, wenn** jede Zahl aus den zehn alten Reitern noch zu finden ist.

### Phase D5: Ziele, Training, Strecken, Fitness (11 bis 14)

Je Seite ein Schritt. Bewertungen im Training mit denselben Zeichen wie auf dem iPhone. „Health data“ heißt „Fitness“.

### Phase D6: Verbindungen und Einstellungen (15 und 16)

1. Dialog „Sync“ wird zur Seite. Ein laufender Abgleich darf nicht abbrechen, wenn man die Seite wechselt.
2. „User“ und „Settings“ werden eine Seite. Lange Teile bleiben Dialoge: eigene Zonengrenzen, KI (30), Speicher (31).

### Phase D7: Heatmap, Galerie, Vergleichen (17 bis 19)

Nur Rahmen, Knöpfe und Karten angleichen.

### Zum Schluss jeder Phase

`docs/ui` und die Bilder dort anpassen, `gates.py full`, keine Funktion aus Abschnitt 4 verloren.

**Reihenfolge:** D1, D2, D4, dann D5 bis D7 in beliebiger Folge. D3, sobald das iPhone die Werte schickt.

## 7. Noch nicht gestaltet

- Leere Zustände außer den Tageswerten, erster Start
- Kleinere Dialoge: Einheit bearbeiten (Inhalt wie iPhone 25 und 26), eigene Zonengrenzen, Fotos beim Hinzufügen kopieren oder verknüpfen
- Aktivität ohne GPS: ganze Strecke zeichnen
- Radfahren in den Reitern: Abschnitte von 5 km, km/h statt Tempo
- Bestätigungen und Fehlermeldungen
- Englisch und Französisch

## 8. Entschieden (26.12.2026)

- **Kreise im Kalender** zeigen auf beiden Geräten die Distanz des Tages. Der Desktop zeigt heute die Zeit und wird angepasst.
- **Aktivität öffnen:** Ein Klick öffnet sie im selben Fenster, ein Doppelklick in einem eigenen. In der Liste (05) wählt ein Klick auf die Zeile sie weiterhin für die Detailleiste aus; der Titel und „Aktivität öffnen“ öffnen sie im selben Fenster.
