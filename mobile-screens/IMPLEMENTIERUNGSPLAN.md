# Implementierungsplan: Design der iPhone-App

Stand: 26.12.2026. Arbeitsbranch: `feature/mobile-app-design`. Geprüft gegen `main` (90521c8), `origin/preview/companion` (391f71a) und `fix/ai-coach` (2a20254); die Phasen 8 bis 13 gegen `agent/stand` (71dca46).

## 1. Was in diesem Ordner liegt

| Ordner | Inhalt |
|---|---|
| `png/hell`, `png/dunkel` | Alle Screens als Bild, 2× (780 px breit) |
| `html` | Dieselben Screens zum Anklicken, offline im Browser. Einstieg: `html/01-uebersicht-monat-hell.html` |

| Nr. | Screen | Ersetzt oder ergänzt in `mobile/lib` |
|---|---|---|
| 01 | Übersicht Monat | `screens/home_screen.dart` |
| 02 | Übersicht Woche | `screens/home_screen.dart` |
| 03 | Übersicht Tag | `screens/home_screen.dart` |
| 04 | Aktivität | `screens/workout_screen.dart` |
| 05 | Karte | neu |
| 06 | Verbindungen | neu; Einstieg zu `inventory_screen.dart` |
| 07 | App verbinden | neu |
| 08 | Mac koppeln | neu |
| 09 | Auswertung | neu; Einstieg über eine Zeile in 04 |
| 10 | Auswertung ohne Herzfrequenz | Zustand von 09 |
| 11 | Tageswerte Tag | Tab „Tageswerte“, bisher `day_card.dart` |
| 12 | Tageswerte Woche | neu |
| 13 | Tageswerte Monat | neu |
| 14 | Trends | neu; Einstieg über „Trend anzeigen“ in 13 |
| 15 | Ziele | neu; Einstieg über 21 und „Alle zeigen“ in 11 bis 13 |
| 16 | Einstellungen | neu; Einstieg über 21. `16b` zeigt das Eingabeblatt |
| 17 | Einstellungen ohne Angaben | Zustand von 16 |
| 18 | Herzfrequenzzonen | neu; Einstieg über 16 |
| 19 | Herzfrequenzzonen ohne Maximalpuls | Zustand von 18 |
| 20 | Angaben abgleichen | neu; erscheint beim Koppeln, wenn sich Angaben unterscheiden |
| 21 | Mehr | neu; vierter Eintrag der Navileiste |
| 22 | Training | neu; Einstieg über 21. `22b` zeigt die Rückfrage beim Löschen |
| 23 | Training ohne Plan | Zustand von 22 |
| 24 | Neuer Trainingsplan | neu, drei Schritte: `24`, `24b`, `24c` |
| 25 | Einheit | neu; geplante Einheit bearbeiten |
| 26 | Einheit mit Lauf | Zustand von 25 mit Bewertung und zugeordnetem Lauf |
| 27 | Neues Ziel | neu; Einstieg über das Plus in 15. `27b` zeigt ein ausgefülltes Beispiel |
| 28 | Ziel bearbeiten | neu; Einstieg über „Bearbeiten“ in 15 |
| 29 | Strecken | neu; Einstieg über 21 |
| 30 | Abschnitt | neu; Einstieg über 29 und 04 |
| 31 | Strecken ohne Mac | Zustand von 29 |
| 32 | Schuhe und Räder | neu; Einstieg über 16. `32b` zeigt das Eingabeblatt |
| 33 | Ziele ohne Ziel | Zustand von 15 |
| 34 | Werte erklärt | neu; Einstieg über „Was der Wert bedeutet“ in 13. `34b` bis `34f` zeigen Schlaf, Ruhepuls, HRV, Gewicht und VO2max |
| 35 | Training mit mehreren Plänen | Zustand von 22. `35b` zeigt einen geplanten, `35c` einen beendeten Plan |
| 36 | Neuer Plan: kurz und ehrgeizig | Zustand von 24, Schritt 3, mit Hinweisen |
| 37 | Neuer Plan: wenig gelaufen, keine Tempi | Zustand von 24, Schritt 3, mit Hinweisen |

Am 26.12.2026 geändert: 01 bis 06, 11 bis 13, 15, 16 und 17. `04b` zeigt die Auswahl der Schuhe.

Die Entwürfe für die Desktop-App liegen in `desktop-screens`, mit eigenem Plan.

Alle Werte in den Entwürfen sind Beispieldaten.

## 2. Ausgangslage

- `feature/mobile-app-design` steht seit dem 24.12.2026 auf dem Stand von `origin/preview/companion` (391f71a). Der Code für Apple Health, Modell, Screens, Texte und Tests ist damit vorhanden. `main` liegt 9 Commits dahinter.
- **Migration 67 ist doppelt vergeben.** Auf `main` legt sie `activities.source`, `deleted_sources` und `skipped_sources` an. Auf `fix/ai-coach` räumt sie Altlasten der ersten Version auf. Eine Datenbank, die schon auf 67 steht, bekommt die jeweils andere nie. Das muss vor dem Zusammenführen und vor Phase 4 gelöst sein.
- Die ADRs 0001 bis 0008 liegen nur auf `fix/ai-coach` und sind alle „proposed“. Vor dem ersten neuen ADR müssen sie auf diesen Branch, sonst beginnt die Nummerierung wieder bei 0001.
- Ein Push auf `main`, der `mobile/**` berührt, lädt automatisch einen Build zu TestFlight hoch. Bis zur Freigabe bleibt die Arbeit deshalb im Feature-Branch.
- Bei Pull Requests laufen für `mobile/` keine Tests; `app.yml` prüft nur `app/**`.

- **Stand am 26.12.2026:** Auf `agent/stand` sind laut Commits die Phasen bis 7b weitgehend umgesetzt, darunter Karte, Garmin, Strava-Export, Kopplung, Angaben und Ziele. Die Phasen 8 bis 13 bauen darauf auf. Geprüft sind nur die Stellen, die sie betreffen.

## 3. Entscheidungen

### Entschieden (24.12.2026)

- **„Neu“** heißt: seit dem letzten Öffnen der App dazugekommen.
- **Karte:** stilisiert, aber nicht erfunden. Flüsse, Grünflächen und Straßen erscheinen dort, wo sie wirklich sind. Das Muster in den Entwürfen zeigt nur den Stil.
- **Eigenständig:** Die App funktioniert ohne Mac. Konten verbindest du direkt auf dem iPhone. Der Mac ist eine weitere Verbindung, keine Voraussetzung.
- **Für wen:** zuerst für dich zum Testen, danach auch für andere. Alles wird von Anfang an so gebaut, dass jeder sein eigenes Konto verbindet.
- **Garmin:** Anmeldung mit dem eigenen Garmin-Konto über Garmins Anmeldeseite, Import und Export, ohne eigenen Server. So arbeitet auch RunGap.
- **Strava:** zuerst mit deinen Zugangsdaten, für andere mit einem kleinen Server, der nur die Anmeldung abwickelt.
- **Weitere Anbieter** kommen dazu. Garmin und Strava sind die ersten zwei, keine Sonderfälle.
- **Tageswerte** (25.12.2026): Tag, Woche und Monat wie bei den Aktivitäten. Statt Ringen zeigt der Tag einen Tagesverlauf von 0 bis 24 Uhr.
- **Einstellungen** (25.12.2026): Geburtstag, Geschlecht, Gewicht und Herzfrequenzzonen. Alle Angaben sind und bleiben freiwillig. Mit der Desktop-App werden sie nur abgeglichen, wenn sie benutzt wird.
- **Navileiste** (26.12.2026): vier Einträge. Der vierte heißt „Mehr“ und führt zu Zielen, Training, Strecken und Einstellungen.
- **Sprachen** (26.12.2026): Englisch, Französisch und Deutsch, auf dem iPhone und am Desktop. Weitere können folgen.
- **Ziele** (26.12.2026): auch auf dem iPhone anlegen, ändern und löschen. Erreichte Ziele stehen bei Aktivitäten und Tageswerten, jeweils im passenden Zeitraum. Die App gibt nie ein Ziel vor: Jedes legst du selbst an, mit eigenem Wert und Zeitraum.
- **Schritte** (26.12.2026) sind eine Zielart wie Distanz oder Zeit, kein festes Tagesziel. Die 10.000 in den Entwürfen sind nur ein Beispiel. Das ersetzt die Entscheidung O5 vom 25.12.2026; der Eintrag in `DECISIONS.md` muss angepasst werden.
- **Training** (26.12.2026): wird mit dem Mac abgeglichen und ist in der App pflegbar. Es erscheint nur bei Aktivitäten, nicht bei Tageswerten.
- **Strecken** (26.12.2026): Abschnitte pflegst du nur am Mac. Die App zeigt sie an und kennzeichnet sie in der Aktivität.
- **Schuhe und Räder** (26.12.2026): unter Einstellungen pflegbar, je Aktivität auswählbar.

- **Tageswerte am Desktop** (26.12.2026): Der Desktop bekommt Zugang zu den Tageswerten. Sie kommen vom iPhone (Phase 14). Damit ist auch O6 beantwortet: Der Desktop kennt die Schritte und kann den Stand eines solchen Ziels selbst berechnen.

### Offen

| | Frage | Empfehlung | Nötig vor |
|---|---|---|---|
| O1 | Welche Anbieter kommen nach Garmin und Strava? | Die, die du oder deine Tester nutzen | Phase 5b |

O2 bis O4 sind seit dem 25.12.2026 in `DECISIONS.md` entschieden: Kartendaten über OpenFreeMap, Formeln in Dart statt geteiltem Rust-Code, Kopplung direkt im WLAN. Wo die Phasen 4 bis 7 noch vom gemeinsamen Kern sprechen, gilt `DECISIONS.md`.

### Zu O1: Aufbau für beliebig viele Anbieter

Jeder Anbieter ist ein Modul mit derselben Schnittstelle. Übersicht, Detailscreen, Abgleich und Duplikatprüfung kennen nur diese Schnittstelle, nie einen Anbieternamen.

| Ein Anbieter beschreibt | Beispiel Garmin | Beispiel Strava |
|---|---|---|
| Kennung (bleibt für immer gleich) | `garmin` | `strava` |
| Name und Symbol | Garmin Connect | Strava |
| Anmeldung | Anmeldeseite des Anbieters | OAuth über den kleinen Server |
| Kann importieren, kann exportieren | ja, ja | ja, ja |
| Dateiformate | TCX | TCX, GPX, FIT |
| Kennung seiner App in Apple Health | zu ermitteln | zu ermitteln |
| Grenzen | Abrufe pro Zeitraum | Abrufe pro Zeitraum |

Dazu fünf Aufgaben: anmelden, Liste neuer Aktivitäten holen, eine Aktivität laden, eine hochladen, abmelden.

**Was schon passt:** `connector_links` und `activities.source` speichern die Kennung als freien Text. Ein neuer Anbieter braucht also keine Migration.

**Was sich ändern muss:** Der Desktop behandelt Garmin an vielen Stellen als Sonderfall, zum Beispiel in `commands/garmin.rs`, `db/sources.rs` und `garmin-panel.tsx`. Im gemeinsamen Kern wird Garmin zum ersten Modul der neuen Schnittstelle.

**Drei Arten von Anmeldung** decken voraussichtlich die meisten Anbieter ab: Anmeldeseite des Anbieters, OAuth ohne Geheimnis direkt aus der App, OAuth mit Geheimnis über den Server. Bei jedem neuen Anbieter zuerst klären: Welche Art ist es, was erlauben die Bedingungen, gibt es Export, welche Dateiformate? Erst dann einplanen.

### Garmin

- Der Desktop kann das Nötige schon: Anmelden, Liste, TCX laden, TCX hochladen (`garmin/client.rs`). Auf dem iPhone ersetzt Garmins eigene Seite das Passwortfeld. RunningMate sieht das Passwort nie, und die Bestätigung in zwei Schritten erledigt Garmin selbst.
- **Risiko:** Der Weg ist inoffiziell und [laut einem Entwickler](https://github.com/martin-ueding/geo-activity-playground/issues/528) gegen Garmins Bedingungen. Er kann jederzeit ausfallen. Deshalb muss die App dann verständlich melden, dass Garmin gerade nicht geht, und alles andere weiterlaufen.
- **Vorher prüfen:** Laut derselben Quelle hat Garmin im März 2026 die Anmeldung so geändert, dass die Bibliothek `garth` nicht mehr funktioniert. Der Desktop folgt laut ADR-0006 deren Ablauf. Ein vorhandener Token sagt nichts darüber aus, ob eine neue Anmeldung noch klappt.
- **Rückfallweg:** Garmins [persönlicher Zugang](https://developer.garmin.com/gc-developer-program/overview) mit eigenem Schlüssel, nur Import, als FIT.

### Strava

- Der Token-Tausch verlangt ein [Client-Secret](https://developers.strava.com/docs/authentication/), das nie geteilt werden darf. In einer ausgelieferten App ließe es sich auslesen.
- **Zum Testen:** eigene Strava-App, ID und Secret einmal auf dem iPhone eingeben, im iOS-Schlüsselbund speichern.
- **Für andere:** ein kleiner Server, der Anmeldecodes gegen Tokens tauscht und Tokens erneuert. Er speichert nichts und sieht keine Aktivitäten. ADR-0003 geht heute von „kein eigener Server“ aus und muss dafür angepasst werden.
- Du brauchst als Entwickler ein [Strava-Abo](https://communityhub.strava.com/insider-journal-9/an-update-to-our-developer-program-13428). Bis zehn Nutzer geht es [ohne Prüfung](https://tryterra.co/blog/strava-api-changes-2026), darüber muss Strava zustimmen.
- Laut [Sahha](https://sahha.ai/blog/strava-api-changes-2026/) darf man Strava-Daten nicht über Dritte leiten, laut [SensAI](https://www.sensai.fit/blog/what-syncs-with-strava-2026) nicht für KI nutzen. Im [API-Vertrag](https://www.strava.com/legal/api) habe ich beides nicht gefunden; es kann in der separaten API Policy stehen, die ich nicht geprüft habe. Betroffen wären die KI-Zusammenfassung am Desktop und die Weitergabe an andere Anbieter. Bis das geklärt ist, nur Export.

### Zu O2: Kartendaten

- Der Desktop nutzt fertige Bildkacheln von Esri. Die lassen sich nicht umfärben. Für den Stil der Entwürfe braucht es Vektordaten: Wasser, Grün, Straßen.
- [OpenFreeMap](https://openfreemap.org) liefert solche Kacheln aus OpenStreetMap ohne API-Schlüssel, aber [ohne Verfügbarkeitsgarantie](https://scripts.nuxt.com/scripts/maplibre/guides/styles-and-providers). Die Adresse gehört deshalb in eine einzige Konstante, damit der Anbieter austauschbar bleibt.
- **Datenschutz:** Wer Kacheln lädt, verrät dem Anbieter das Gebiet, also oft die Gegend der eigenen Wohnung. Die Strecke selbst verlässt das iPhone nicht. Nach ADR-0003 braucht der Dienst deine Zustimmung und einen Schalter zum Ausschalten. Ausgeschaltet zeigt die Karte nur die Strecke.
- Die Quellenangabe muss auf der Karte stehen. In den Entwürfen fehlt sie noch.

### Zu O3: Rust teilen oder in Dart nachbauen

Eine eigenständige App braucht, was der Desktop schon kann: Dateien lesen, Doppelte erkennen, GAP, Zonen, Trainingseffekt, Fitness, Garmin.

- **Teilen (Empfehlung):** `analysis`, `importer`, `db` und `garmin` wandern in ein eigenes Crate, das Desktop und iPhone nutzen. Diese vier Module verwenden heute kein Tauri, zusammen rund 17.000 Zeilen samt Tests. Beide Apps zeigen dieselben Zahlen, und Formeln werden einmal geändert. Preis: ein Umbau am Desktop und ein aufwendigerer iOS-Build.
- **Nachbauen in Dart:** einfacher Start, aber zwei Fassungen jeder Formel, die auseinanderlaufen.

Ob sich alles für iOS bauen lässt, vor allem `keyring` und das gebündelte SQLite, zeigt erst ein kurzer Versuch. Der steht am Anfang von Phase 4.

## 4. Farben und Maße

Quelle ist `app/src/index.css`. Werte, die dort nicht stehen, sind mit * markiert.

| Rolle | Hell | Dunkel |
|---|---|---|
| Hintergrund | `#FAFAFA` | `#0A0A0A` |
| Karte | `#FFFFFF` | `#171717` |
| Fläche (Umschalter, Symbolkachel) | `#F5F5F5` | `#262626` |
| Rahmen | `#E5E5E5` | `#2E2E2E`* |
| Text | `#0A0A0A` | `#FAFAFA` |
| Text gedämpft | `#737373` | `#A1A1A1` |
| Text gedämpft auf Fläche | `#5F5F5F`* | `#B4B4B4`* |
| Hauptfarbe | `#701F57` | `#F37651` |
| Text auf Hauptfarbe | `#FFFFFF` | `#35193E` |
| „Neu“-Label | `#AD1759` | `#F6B48F` |
| Text auf „Neu“-Label | `#FFFFFF` | `#35193E` |
| „Neu“-Punkt im Kalender | `#E13342` | `#E13342` |
| Tab-Leiste | `#FAFAFA` | `#35193E` |
| Aktiver Tab | `#701F57` | `#701F57` |
| Laufen | `#E13342` | `#E13342` |
| Radfahren | `#7C4DDB` | `#9B6CF0` |
| Gehen | `#E8802F` | `#D4762A` |
| Kachel Laufen* | `#FCE9EB` | `#35191C` |
| Kachel Radfahren* | `#F0EAFB` | `#271D38` |
| Kachel Gehen* | `#FDF0E6` | `#302217` |
| Tageswerte: Schlaf* | `#DDD0E1` | `#3D2B45` |
| Tageswerte: üblicher Bereich* | `#E3CFDD` | `#4A2D25` |
| Tageswerte: übliche Schritte* | `#E6E6E6` | `#343434` |
| Bewertung: wie geplant* | `#05966A` | `#34D39A` |
| Bewertung: teilweise* | `#B4530A` | `#FBBF25` |
| Bewertung: härter* | `#C2410D` | `#FB923D` |
| Bewertung: leichter* | `#0284C8` | `#38BDF9` |
| Bewertung: verpasst, ausgelassen | `#737373` | `#A1A1A1` |
| Zeichen auf Bewertung* | `#FFFFFF` | `#171717` |
| Abschnitt auf der Karte | `#F37651` | `#FDE3D3` |
| Pokal Gold, Silber, Bronze* | `#B8860B`, `#8A8F98`, `#A9683A` | gleich |
| Karte: Grund* | `#EFECF0` | `#211D23` |
| Karte: Grünfläche* | `#DFEADD` | `#1C2922` |
| Karte: Wasser* | `#DFE8F0` | `#16232E` |
| Karte: Straße* | `#FDFCFD` | `#0E0C0F` |

Verlauf der Streckenfarbe, niedrig nach hoch:
hell `#35193E → #701F57 → #AD1759 → #E13342 → #F37651`,
dunkel `#AD1759 → #E13342 → #F37651 → #F6B48F → #FDE3D3`*.

Herzfrequenzzonen 1 bis 5 nutzen dieselben fünf Farben, Zone 1 mit der ersten. Der Desktop hat in beiden Modi dieselben Zonenfarben; Zone 1 (`#35193E`) ist dort auf dunklem Grund kaum zu sehen, deshalb weicht der dunkle Modus hier ab.

- **Schrift:** Geist, wie am Desktop, als Datei in der App (nicht zur Laufzeit laden). Zahlen mit `FontFeature.tabularFigures()`.
- **Schriftgrößen:** Titel 28, Detailtitel 24, Abschnitt 17, Zeile 16, Nebentext 13, kleinste 11 (nur „Neu“). Halbfett 600.
- **Radien:** Karte 18, Zeile 16, Knopf 14, Umschalter 16 außen und 12 innen.
- **Abstände:** Seitenrand 16, zwischen Karten 14, zwischen Zeilen 8. Tippflächen mindestens 44 × 44.
- Sportfarben nur für Symbole und Flächen, nicht für Text: Orange auf Weiß ist zu blass.

## 5. Phasen

Jeder nummerierte Schritt ist eine eigene Änderung im Sinn von `scope-lock` und ein eigener Commit.

### Phase 0: Basis

1. ~~`feature/mobile-app-design` auf `origin/preview/companion` vorspulen.~~ Erledigt am 24.12.2026.
2. Vorschlag, braucht dein OK, weil es einen Workflow ändert: `flutter analyze` und `flutter test` für `mobile/**` bei Pull Requests auf Ubuntu.

**Fertig, wenn** die vorhandenen Tests auf dem Branch grün sind.

### Phase 1: Theme und Grundbausteine

1. `lib/theme/colors.dart`: Farben aus Abschnitt 4 als `ThemeExtension`, hell und dunkel.
2. `lib/theme/theme.dart`: `ThemeData` für beide Modi. In `main.dart` ersetzt es `colorSchemeSeed: Colors.orange`; der Modus folgt dem System.
3. Geist als Asset samt Lizenzdatei. Die Desktop-App nutzt das npm-Paket mit `woff2`; Flutter braucht `ttf` oder `otf`.
4. Bausteine in `lib/widgets`: Karte, Umschalter (Tag/Woche/Monat, Tempo/Puls/Höhe), Wertkachel, Sportsymbol, Tab-Leiste.
5. Sportsymbole: Läufer und Geher aus `app/src/components/icons.tsx` übernehmen, Fahrrad aus Lucide. Andere Sportarten aus `sport_names.dart` bekommen ein gemeinsames neutrales Symbol.
6. `inventory_screen.dart` und `day_card.dart` übernehmen nur Farben und Schrift. Die neue Gestaltung der Tageswerte kommt mit Phase 3d.

**Fertig, wenn** die App in beiden Modi mit den neuen Farben startet und alle Funktionen von vorher noch da sind.

### Phase 2: Übersicht (Screens 01 bis 03)

1. **Daten je Zeitraum lesen.** Heute lädt `readSnapshot` die 30 neuesten Trainings, jeweils mit Strecke und Herzfrequenz. Für den Kalender braucht `HealthSource` eine Abfrage `workouts(from, to)` ohne Details. Strecke und Herzfrequenz kommen erst, wenn eine Aktivität oder die Tagesansicht sie zeigt.
2. **Auswertung ohne Oberfläche** in `lib/health/period.dart`: Trainings eines Tages, einer Woche, eines Monats; Summen für Distanz, Zeit und aktive Tage. Woche beginnt am Montag. Tage nach Kalenderdatum bilden, wie in `health_reader.dart`, wegen der Zeitumstellung.
3. **Monat:** Kreisdurchmesser 29 bis 38 px nach Distanz des Tages. Aktive Tage ohne Distanz (Yoga, Kraft) bekommen den kleinsten Kreis. Tippen filtert die Liste, „Alle zeigen“ hebt es auf.
4. **Woche:** Balken nach Distanz, relativ zum längsten Tag der Woche. Tage ohne Distanz mit Mindesthöhe.
5. **Tag:** Kalenderband und Tagesverlauf. Die Skala reicht von 6 bis 22 Uhr und wird weiter, wenn eine Aktivität davor oder danach liegt.
6. **„Neu“:** Beim Öffnen vergleicht die App mit den Aktivitäten, die sie beim letzten Öffnen kannte. Was dazukam, trägt das Label, bis die App das nächste Mal geöffnet wird. Kurzes Wechseln zu einer anderen App zählt nicht als neues Öffnen; Vorschlag: erst nach 30 Minuten im Hintergrund. Beim allerersten Start gilt nichts als neu. Nötig ist ein kleiner Speicher, zum Beispiel `shared_preferences` (neue Abhängigkeit).
7. **Leere und Fehlerzustände:** vorhandene Texte `noWorkouts`, `accessHint` und `readFailed` weiter nutzen. Ziehen zum Aktualisieren bleibt.

**Tests:** Monat mit 4, 5 und 6 Wochenzeilen, Jahreswechsel, zwei Aktivitäten an einem Tag, Aktivität über Mitternacht, Aktivität ohne Distanz, erster Start ohne „Neu“.

**Fertig, wenn** Tag, Woche und Monat dieselben Summen für dieselben Tage zeigen und das Label „Neu“ beim nächsten Öffnen der App verschwindet.

### Phase 3: Aktivität (Screen 04)

1. **Detailscreen** mit Kalenderband, das über Wochen blättert, und Umschalter bei mehreren Aktivitäten am Tag.
2. **Werte:** Distanz und Dauer sind da. Tempo wird berechnet (Laufen und Gehen min/km, Rad km/h). Höhenmeter sind die Summe aller Anstiege aus `RoutePoint.altitude`, ungeglättet wie am Desktop (`docs/metrics/activity-data.md`). Energie steht nicht im Entwurf, wird heute aber angezeigt: als weitere Kachel behalten. Fehlt ein Wert, entfällt die Kachel.
3. **Herzfrequenz:** `HeartRatePainter` bleibt, bekommt nur die neuen Farben. Den Hinweis auf eine andere Messquelle behalten.
4. **Karte:** In dieser Phase nur die Strecke auf ruhigem Grund. Der Kartengrund kommt mit Phase 3c.
5. **„Synchronisiert mit“:** In dieser Phase nur die Quelle zeigen (`sourceName`). Die übrigen Zeilen kommen mit den Phasen 5 bis 7, damit nichts vorgetäuscht wird.

**Tests:** Strecke mit einem Punkt, Strecke mit Lücke, Aktivität ohne Strecke oder Herzfrequenz.

**Fertig, wenn** eine echte Aktivität aus Apple Health vollständig dargestellt wird.

### Phase 3b: Auswertung, Verlauf (Screens 09 und 10, oberer Teil)

1. **Einstieg:** Zeile „Auswertung“ im Detailscreen. Sie entfällt, wenn es weder Strecke noch Herzfrequenz gibt.
2. **Eine gemeinsame Achse:** Höhe, Herzfrequenz und Tempo mit GAP liegen übereinander auf derselben Kilometerachse. Ein Finger auf dem Verlauf verschiebt die Linie durch alle Kurven und zeigt die Werte an dieser Stelle. Senkrechtes Wischen scrollt weiter.
3. **GAP** nach `docs/metrics/pace.md`, nur für Laufen und Gehen. Tempo grau dahinter, GAP in der Hauptfarbe. Beim Rad steht dort nur die Geschwindigkeit.
4. **Ausreißer:** unplausible Tempowerte weglassen, Grenzen wie in `docs/metrics/activity-data.md`. Kurven auf etwa 300 Punkte reduzieren.
5. **Herzfrequenz ohne Strecke** (Laufband): Achse in Minuten statt Kilometern, Höhe und GAP entfallen.
6. Die Herzfrequenzlinie ist erst mit bekannten Zonen eingefärbt, vorher einfarbig.

**Was wann erscheint**

| Block | Braucht | Sonst |
|---|---|---|
| Höhe | Strecke mit Höhenwerten | entfällt |
| Herzfrequenz | Herzfrequenz | entfällt |
| Tempo | Strecke | entfällt |
| GAP | Strecke mit Höhenwerten, Laufen oder Gehen | nur Tempo |
| Zonen | Herzfrequenz und Zonen im Profil | Hinweis, was fehlt |
| Trainingseffekt | Herzfrequenz | Hinweis (Screen 10) |
| Fitness-Trend | Training mit Herzfrequenz in den 90 Tagen davor | entfällt |

Fehlt die Herzfrequenz, steht ein Hinweis da statt mehrerer leerer Kästen. Zonen, Trainingseffekt und Fitness-Trend kommen mit Phase 6; bis dahin zeigt der Screen nur den Verlauf.

**Tests:** GAP gegen dieselben Beispiele wie die Rust-Tests, flache Strecke (GAP gleich Tempo), Aktivität ohne Höhe, ohne Herzfrequenz, ohne Strecke.

**Fertig, wenn** GAP und Höhenmeter für dieselbe Aktivität mit der Desktop-App übereinstimmen.

### Phase 3c: Karte (Screen 05)

Voraussetzung: O2 entschieden.

1. **Eigener Kartenstil** mit genau vier Ebenen: Grund, Grünflächen, Wasser, Straßen. Farben aus Abschnitt 4, hell und dunkel. Keine Beschriftungen, keine Gebäude, keine Symbole.
2. **Straßen** als helle Bänder auf dem etwas dunkleren Grund, große breiter als kleine. So entsteht der Eindruck von Blöcken wie im Entwurf, nur mit dem echten Straßennetz. Auf dem Land wird die Karte entsprechend leerer; Feld- und Waldwege deshalb mitzeichnen.
3. **Wasser:** Flächen und Flussläufe, auch schmale. Verläuft die Strecke am Fluss, ist er zu sehen.
4. **Strecke** darüber, mit Rand in Grundfarbe. Färbung nach Tempo, Puls oder Höhe, Kilometermarken, Kurve. Puls und Höhe nur, wenn es Daten gibt. Die Skala endet beim 5. und 95. Perzentil, damit GPS-Ausreißer die Farben nicht verzerren.
5. **Vorschau** im Detail- und Tagesscreen als fertiges Bild, einmal erzeugt und gespeichert. Nicht mehrere lebende Karten in einer Liste.
6. **Ohne Netz** oder ausgeschaltet: gespeicherte Kacheln, sonst nur die Strecke. Nie eine Fehlermeldung an dieser Stelle.
7. Quellenangabe unten rechts.

MapLibre kann Vektorkacheln mit eigenem Stil zeichnen. Welches Flutter-Paket dafür taugt, ist noch zu prüfen.

**Fertig, wenn** ein Lauf an einem bekannten Fluss diesen am richtigen Ort zeigt, in beiden Modi, auch im Flugmodus nach dem ersten Laden.

### Phase 3d: Tageswerte (Screens 11 bis 14 und 34)

Braucht nur Apple Health, weder Netz noch Mac. Sie hängt nicht von Phase 3c ab.

1. **Daten:** `HealthSource.steps(from, to)` je Stunde abfragen, `asleep(from, to)` für den Schlafblock. Die übrigen Werte stehen in `DailyValues`. Stunden nur für den gezeigten Tag und den üblichen Verlauf laden, nicht für alle Tage im Voraus.
2. **Berechnung ohne Oberfläche**, eigene Datei in `lib/health`:
   - **Üblicher Bereich:** 10. bis 90. Perzentil der 60 Tage davor. In Trends gilt er für den gewählten Zeitraum. Vorschlag: erst ab 14 Messwerten zeigen, vorher nur den Wert.
   - **Übliche Schritte:** Mittel je Stunde aus denselben 60 Tagen. „Üblich bis jetzt“ ist die Summe bis zur aktuellen Uhrzeit.
   - **Training und Alltag:** Schritte im Zeitraum einer Aktivität zählen als Training, alle anderen als Alltag.
   - **Schlaf** gehört zu dem Tag, an dem du aufwachst.
3. **Tag (11):** Schlaf als Block, Alltagsschritte je Stunde als Balken, Aktivitäten in ihrer Sportfarbe, dahinter blass die üblichen Schritte. Aktivitätsblöcke haben immer volle Höhe und zeigen nur, wann etwas war. Die gestrichelte Linie für „jetzt“ gibt es nur heute. Tage mit Zeitumstellung haben 23 oder 25 Stunden.
4. **Messwerte (11):** Schlaf, Ruhepuls, HRV, VO2max und Gewicht als Punkt im üblichen Bereich. Die Beschriftung nennt nur die Lage, etwa „niedriger als üblich“, ohne Wertung wie gut oder schlecht. Fehlt der Wert an diesem Tag, steht der letzte mit Datum da. Gibt es gar keinen, entfällt die Zeile.
5. **Woche (12):** Schritte je Tag, geteilt in Alltag und Training, mit Linie für den üblichen Wert. Darunter jeder Messwert als Wochenschnitt mit Unterschied zur Vorwoche.
6. **Monat (13):** Ein Messwert zur Auswahl, der Kalender füllt sich danach. Schritte beginnen bei null, die anderen Werte knapp unter dem Tiefstwert des Monats, sonst wären keine Unterschiede zu sehen. „Veränderung“ vergleicht den Schnitt des Monats mit dem des Vormonats. Der laufende Tag zählt bei Schritten nicht mit, bis er vorbei ist.
7. **Trends (14):** 1, 3 oder 6 Monate oder 1 Jahr. Linie im 7-Tage-Schnitt, bei Gewicht und VO2max über 14 Tage, weil sie seltener gemessen werden. „Veränderung“ vergleicht den Anfang der Linie mit dem Ende. Darunter Kilometer pro Woche auf derselben Zeitachse. Ziehen liest einen Tag ab.
8. **Werte erklärt (34):** siehe unten.
9. **Ziele** erscheinen erst mit Phase 7b. Bis dahin entfällt der Abschnitt „Ziele“ in 12 und 13.

**Werte erklärt (34)** erklärt, was der Monat (13) zeigt. Der Knopf in 13 öffnet den Screen mit dem dort gewählten Messwert; oben lässt sich wechseln. Für jeden Messwert gleich aufgebaut:

| Abschnitt | Inhalt |
|---|---|
| Name und ein Satz | was gemessen wird |
| Wofür der Wert steht | Bedeutung, was ihn beeinflusst, wie man ihn vergleicht |
| So liest du den Kalender | wo die Säule beginnt, mit Beispielen für niedrig, mittel, Monatshoch und kein Wert |
| Die Zahlen darunter | Höchster, Niedrigster, Veränderung |
| Woher er kommt | Gerät und Weg über Apple Health |
| Hinweis | die eine Besonderheit des Messwerts |

- Die Texte stehen fest in der App, in allen drei Sprachen (Phase 8). Sie brauchen kein Netz und nennen keine Werte des Nutzers.
- **Text und Rechnung müssen zusammenpassen.** Schritte: Säule ab null. Alle anderen: Beginn 35 % der Monatsspanne unter dem Tiefstwert. Ändert sich die Rechnung, ändert sich der Text mit.
- **Keine Wertung und kein ärztlicher Rat.** Übliche Bereiche stehen nur bei Schlaf und Ruhepuls und nennen, für wen sie gelten.
- **VO2max** gibt es zweimal: von der Uhr (hier) und aus deinen Läufen (Desktop, „Fitness“). Der Text sagt, dass beide abweichen können.
- Derselbe Text erscheint am Desktop neben dem Monat. Er wird deshalb aus einer gemeinsamen Vorlage gepflegt.

Quellen: Schlaf ab 7 Stunden für Erwachsene von 18 bis 60 Jahren ([CDC](https://www.cdc.gov/sleep/data-and-statistics/Adults.html)); Ruhepuls 60 bis 100, bei gut Trainierten näher an 40 ([Mayo Clinic](https://www.mayoclinic.org/healthy-lifestyle/fitness/expert-answers/heart-rate/faq-20057979)); VO2max als Schätzung beim Gehen, Laufen und Wandern im Freien ([Apple](https://support.apple.com/en-gb/108790)).

**Mit dem Code verglichen** (`health_reader.dart`): HRV ist der Schnitt des Tages, Ruhepuls, Gewicht und VO2max sind der letzte Wert des Tages. Ändert sich das, ändert sich der Text mit.

**Tests:** Öffnen aus 13 mit jedem Messwert, große Schrift, alle drei Sprachen; dazu Tag ohne Schlafdaten, Nacht über Mitternacht, Zeitumstellung, Aktivität über eine volle Stunde hinweg, weniger als 14 Messwerte, Messwert ohne jeden Eintrag, Jahreswechsel.

**Fertig, wenn** die Schritte eines Tages mit Apple Health übereinstimmen und Alltag und Training zusammen genau diese Zahl ergeben.

### Phase 4: Eigener Speicher und gemeinsamer Kern

Bisher liest die App Apple Health bei jedem Start neu. Für Konten braucht sie eigene Daten.

1. **Versuch:** ein kleines Rust-Crate mit SQLite für iOS bauen und aus Flutter aufrufen, auch in der GitHub Action. Klappt das nicht mit vertretbarem Aufwand, O3 neu entscheiden.
2. **ADR vorschlagen** (`/adr`): gemeinsamer Kern für Desktop und iPhone.
3. **Migration 67 bereinigen** (siehe Abschnitt 2). Beide Apps teilen danach dasselbe Schema.
4. **Kern herauslösen**, Modul für Modul, ohne Verhalten zu ändern. Die Tests des Desktops bleiben die Absicherung.
5. **Apple Health als Quelle:** Aktivitäten als TCX in den Kern geben, mit `source = 'healthkit'` und der ID aus Apple Health. So bleibt das Archiv die Quelle (ADR-0004).
6. **Ohne GPS:** Am Desktop warten solche Dateien auf eine gezeichnete Route. Auf dem iPhone sollen Laufbandeinheiten trotzdem in der Übersicht stehen. Das muss der Kern erlauben.

**Fertig, wenn** GAP, Höhenmeter und Kalorien derselben Datei auf beiden Geräten gleich sind.

### Phase 5: Konten verbinden (Screens 06 und 07)

1. **Garmin-Anmeldung am Desktop testen**, mit einem zweiten Benutzerkonto auf dem Mac, ohne dich im ersten abzumelden. Klappt sie nicht mehr, zuerst den neuen Weg finden.
2. **ADRs vorschlagen:** Anbieter-Schnittstelle; Netzwerkzugriff des iPhones; ADR-0006 ablösen (Anmeldung über Garmins Seite); ADR-0003 anpassen (kleiner Anmeldeserver).
3. **Anbieter-Schnittstelle im Kern**, dazu ein Testanbieter ohne Netz. Mit ihm lassen sich Abgleich, Fehler und Duplikate prüfen.
4. **Garmin als erstes Modul:** Import und Export. Zugangsdaten nur im iOS-Schlüsselbund. Der Desktop nutzt danach dasselbe Modul.
5. **Screen 06 aus der Anbieterliste erzeugen**, nicht fest einbauen. Verbundene oben, weitere darunter. Ab etwa acht Anbietern bekommt „Hinzufügen“ eine eigene Seite mit Suche.
6. **Screen 07 für alle Anbieter:** gleicher Aufbau, Richtung und Sportarten je nach Anbieter. Kann er nur importieren, entfällt der Schalter für Export.
7. **Doppelte:** Anbieter schreiben oft auch in Apple Health. Zwei Regeln: Was in Apple Health von einem direkt verbundenen Anbieter stammt, wird übersprungen; erkennbar an `sourceId`. Für alles andere greift die Prüfung nach Tag und Distanz. Es bleibt ein Eintrag, und „Synchronisiert mit“ nennt alle Quellen.
8. **Reihenfolge beim Abgleich:** zuerst direkt verbundene Anbieter, Apple Health zuletzt. Kommt dieselbe Aktivität von mehreren, gewinnt die Fassung mit Strecke und Herzfrequenz.
9. **Keine Kreise beim Export:** Eine Aktivität geht nie an einen Anbieter, von dem sie stammt oder der sie schon hat. Mit jedem Anbieter mehr wird das wichtiger. Export ist je Anbieter einzeln einschaltbar und anfangs aus.
10. **Screen 04:** Der Block „Synchronisiert mit“ zeigt nur Anbieter, die verbunden sind oder die Aktivität schon haben. Sonst wird die Liste mit jedem neuen Anbieter länger. Der Zeitpunkt steht in `linked_at`, wird von `links()` aber noch nicht geliefert.
11. **Fehler je Anbieter:** Fällt einer aus, laufen die anderen weiter. Screen 06 zeigt den Fehler nur bei ihm.
12. **Auslöser:** beim Öffnen und über „Jetzt synchronisieren“. Abgleich im Hintergrund später.

**Tests**, alle mit dem Testanbieter: abgelaufene Anmeldung, abgebrochener Abruf, ein Anbieter fällt aus, dieselbe Aktivität aus drei Quellen, kein Rück-Export zur Quelle, gelöschte Aktivität kommt nicht wieder.

**Fertig, wenn** die App ohne Mac Aktivitäten aus Apple Health und Garmin zusammen zeigt, nichts doppelt ist und der Testanbieter ohne Änderung an Übersicht, Detailscreen und Abgleich dazukam.

### Phase 5b: Strava und weitere Anbieter

1. **Strava** mit deinen Zugangsdaten, zuerst Export.
2. **FIT lesen:** Der Import kennt bisher TCX und GPX. FIT ist bei Sportuhren verbreitet und dürfte für weitere Anbieter nötig sein. Im Archiv landet weiterhin TCX, das Original liegt daneben wie heute bei GPX (ADR-0004).
3. **Kleiner Anmeldeserver**, sobald andere Strava nutzen sollen. So gebaut, dass weitere Anbieter mit Geheimnis dazukommen können.
4. **Weitere Anbieter** nach O1, jeder als eigener Schritt: Bedingungen und Anmeldung klären, Modul schreiben, Texte, Symbol, Tests.

**Fertig, wenn** ein neuer Anbieter nur aus einem Modul, einem Listeneintrag und Texten besteht.

### Phase 5c: Einstellungen (Screens 16 bis 19)

Voraussetzung: Phase 4, weil die Angaben im gemeinsamen Speicher liegen. Muss vor Phase 6 fertig sein.

1. **Angaben:** Geburtstag, Geschlecht, Gewicht, Maximalpuls, Ruhepuls. Jede ist einzeln leer, änderbar und entfernbar. Die App fragt nie beim Start danach und sperrt nichts. Fehlt etwas, nennt die Zeile, wofür die Angabe gut wäre.
2. **Grenzen** wie am Desktop (`validation.ts`): Gewicht 20 bis 300 kg, Ruhepuls 30 bis 120, Maximalpuls 100 bis 230 und über dem Ruhepuls. Die Entwürfe prüfen Letzteres nicht.
3. **Eingabe** in einem Blatt von unten (16b). „Fertig“ speichert, Schließen verwirft, „Entfernen“ leert. Tippen auf die Zahl öffnet die Tastatur, sonst dauert ein Sprung um 20 kg zu lange. Für den Geburtstag die Datumsauswahl von iOS nehmen.
4. **Apple Health** ergänzt nur, was du nicht selbst angegeben hast. Das Gewicht folgt der letzten Messung. Der Ruhepuls (Schnitt der letzten 7 Tage) ist nur ein Vorschlag zum Antippen, sonst verschieben sich die Zonen nach Karvonen jeden Tag. Ob das Paket `health` auch Geburtstag und Geschlecht liest, ist zu prüfen; beides braucht eine zusätzliche Freigabe.
5. **Zonen** aus dem Kern (`resolve_zones`), mit denselben drei Methoden: Prozent vom Maximalpuls, Karvonen, eigene Grenzen. Eigene Grenzen bleiben beim Wechsel erhalten. Der Vorschlag dafür kommt aus dem Maximalpuls, sonst aus 220 minus Alter.
6. **Fehlt etwas für die Methode,** zeigt Screen 19, was. Der Hinweis in der Auswertung führt ebenfalls hierher.
7. **„Alle Angaben löschen“** fragt vorher nach. Ist ein Mac gekoppelt, muss die Nachfrage sagen, dass die Angaben auch dort verschwinden.

**Tests:** alles leer, nur Geburtstag, nur Maximalpuls, Karvonen ohne Ruhepuls, 29. Februar, Entfernen einer Angabe aus Apple Health, Zonen gegen die Beispiele in `docs/metrics/heart-rate-zones.md`.

**Fertig, wenn** die App ohne jede Angabe vollständig benutzbar ist und die Zonen bei gleichen Angaben mit dem Desktop übereinstimmen.

### Phase 6: Zonen, Effekt und Fitness-Trend (Screens 09 und 10, unterer Teil)

1. **Angaben** kommen aus Phase 5c. VO2max gibt es oft schon in Apple Health.
2. **Werte aus dem Kern:** Zeit in Zonen, Trainingseffekt, Effekt-Score, Fitness-Trend. Ersatzwerte wie in `docs/metrics/trainings-effect.md`, mit Hinweis, was fehlt.
3. **Fitness-Trend:** Die Kurve beginnt bei der ersten bekannten Aktivität mit Herzfrequenz. Kennt das iPhone weniger Historie als der Mac, weichen die Werte ab, bis beide abgeglichen sind.
4. **Erholungszeit:** Am Desktop gibt es zwei, aus EPOC und aus dem Effekt-Score, und sie können weit auseinanderliegen. Der Entwurf zeigt nur die aus EPOC.

**Fertig, wenn** iPhone und Mac bei gleichen Daten und gleichem Profil dieselben Zahlen zeigen.

### Phase 7: Mac verbinden (Screens 06 und 08)

Voraussetzung: O4 entschieden.

1. **ADR vorschlagen:** Verbindung im lokalen Netz.
2. **Mac, Backend:** kleiner Dienst, nur aktiv, wenn die Kopplung eingeschaltet ist, per Bonjour auffindbar. ADR-0001 bleibt gewahrt.
3. **Mac, Oberfläche:** neuer Eintrag „iPhone“ in `connectors-dialog.tsx` mit Codeeingabe und „Trennen“. Screen 08 setzt ihn voraus.
4. **iPhone:** `Info.plist` braucht `NSLocalNetworkUsageDescription` und `NSBonjourServices`, in allen Sprachen der App.
5. **Abgleich in beide Richtungen:** Aktivitäten als TCX mit Quelle und ID, dazu Löschungen. Die persönlichen Angaben folgen mit Phase 7a. Haben beide dasselbe Garmin-Konto, erkennt der Kern die gleiche Garmin-ID.
6. **Regel für Konflikte** festlegen: Titel am Mac geändert, Aktivität am iPhone gelöscht. Vorschlag: Die letzte Änderung gewinnt, Löschen schlägt Ändern.

**Sicherheit:** Es gehen Gesundheits- und Ortsdaten durchs WLAN. Die Verbindung ist verschlüsselt. Der Code gilt kurz und nur einmal und wird nach wenigen Fehlversuchen ungültig. Aus sechs Ziffern allein darf kein Schlüssel abgeleitet werden; dafür gibt es passwortbasierte Verfahren wie SPAKE2. Bitte nicht selbst entwerfen.

**Fertig, wenn** ein Lauf vom iPhone am Mac erscheint und umgekehrt, ein zweiter Abgleich nichts ändert und ein fremdes Gerät abgewiesen wird.

### Phase 7a: Angaben abgleichen (Screens 16 und 20)

Voraussetzung: Phasen 5c und 7.

1. **Desktop muss leere Angaben zulassen.** Die Tabelle `users` kann das schon, das Formular nicht: `UserInput` und `validateProfile` verlangen Name, Gewicht, Größe, Geburtstag, Ruhe- und Maximalpuls. Nur das Geschlecht ist freiwillig, lässt sich aber nicht wieder leeren. Ohne diese Änderung kann das iPhone keine unvollständigen Angaben abgleichen, die der Desktop danach noch speichern kann.
2. **Zeitpunkt der Änderung je Angabe** speichern, auch für entfernte. `users` kennt ihn heute nicht; das braucht eine neue Migration am Ende von `MIGRATIONS`.
3. **Erstes Koppeln:** Was nur ein Gerät kennt, wird übernommen. Unterscheidet sich etwas, fragt Screen 20. Gleiche Werte werden nicht gezeigt.
4. **Danach** gilt je Angabe die letzte Änderung, ohne Nachfrage. Entfernen zählt als Änderung.
5. **Zonen:** Methode und eigene Grenzen übertragen, nie die berechneten Zonen.
6. **Nur am Desktop** bleiben Name, Größe, eigene VO2max, Schuhe und Fahrräder. Der Abgleich fasst sie nicht an.
7. **Schalter aus:** Beide Seiten behalten ihren Stand. Beim Einschalten gilt wieder die Regel für das erste Koppeln.
8. **Gewicht:** Ein neues Gewicht gilt am Desktop nur für Aktivitäten, die danach importiert oder neu berechnet werden. Das bleibt so.

**Fertig, wenn** eine Änderung und ein Entfernen in beide Richtungen ankommen und ein leeres iPhone nie Angaben am Mac löscht.

### Phase 7b: Ziele (Screen 15, Abschnitt „Ziele“ in 12 und 13)

Voraussetzung: Phase 7. Die Ziele entstehen am Mac (`docs/ui/goals.md`), das iPhone zeigt sie nur an.

1. **Abgleich** um Ziele erweitern, vorerst nur vom Mac zum iPhone.
2. **Berechnung aus dem gemeinsamen Kern:** Stand, Serie, frühere Zeiträume. Nicht in Dart nachbauen.
3. **Anzeige:** Wochenziele in 12, Monatsziele in 13, alle in 15. Höchstens zwölf frühere Zeiträume als Balken, wie am Desktop.
4. **Ohne gekoppelten Mac** entfällt der Abschnitt. Ziele auf dem iPhone anzulegen, ist ein späterer Schritt.
5. **Pflegen auf dem iPhone und Ziele für Schritte** kommen mit Phase 10.

**Fertig, wenn** jedes Ziel auf beiden Geräten denselben Stand und dieselbe Serie zeigt.

### Phase 8: Drei Sprachen

Zuerst, weil jede weitere Phase neue Texte bringt.

1. **Texte:** `mobile/lib/texts.dart` kennt heute zwei Sprachen und unterscheidet sie mit `_german`; `_text(english, german)` kommt rund 435-mal vor. Vorschlag: Französisch als drittes Pflichtargument. So lässt sich die App nicht bauen, wenn eine Übersetzung fehlt. `sport_names.dart` genauso.
2. **Auswahl:** Die App folgt der Sprache des iPhones, sonst Englisch. Die Zeile „Sprache“ in 16 öffnet die Einstellungen von iOS; dort lässt sich die Sprache je App wählen. Kein eigener Umschalter.
3. **iOS:** `fr` in `CFBundleLocalizations` ergänzen, dazu `fr.lproj` mit den Begründungen für Apple Health, lokales Netzwerk und alle weiteren Freigaben.
4. **Zahlen, Datum, Mehrzahl** über `intl`, nie von Hand. Im Französischen gehört die Null zur Einzahl („0 activité“), und vor Prozentzeichen und Doppelpunkt steht ein geschütztes Leerzeichen.
5. **Keine zusammengesetzten Sätze** aus Einzelteilen. Zielnamen wie „3 Läufe pro Woche“ brauchen je Sprache eine eigene Vorlage.
6. **Erzeugte Namen** von Zielen und Plänen nicht als Text speichern, wenn du keinen eigenen vergibst. Sonst steht auf einem französischen iPhone ein deutscher Name. Prüfen, was der Mac heute überträgt.
7. **Begriffe** einmal festlegen, in einer Liste mit drei Spalten. Englisch und Deutsch kommen aus `en.json` und `de.json` der Desktop-App. Die französische Spalte prüfst du, bevor übersetzt wird.
8. **Platz:** Französische Texte sind oft länger. Navileiste, Umschalter und Wertkacheln in allen drei Sprachen prüfen, auch auf dem schmalsten iPhone und mit großer Schrift.

**Tests:** Vergleichsbilder der wichtigsten Screens in allen drei Sprachen, Zahlen und Datum je Sprache, Einzahl und Mehrzahl mit 0, 1 und 2.

**Fertig, wenn** die App in jeder der drei Sprachen vollständig ist und nirgends ein Text in einer anderen Sprache steht.

### Phase 8b: Französisch am Desktop

Unabhängig vom iPhone. Der Desktop ist darauf vorbereitet: Die Einstellung kennt `fr` schon, zeigt aber mangels Übersetzung Englisch.

1. **`fr.json`** neben `de.json`, mit allen rund 970 Texten, und in `i18n/index.ts` eintragen. Die Schlüssel sind die englischen Texte.
2. **Mehrzahl** nach den Regeln des Französischen, auch für große Zahlen (`_one`, `_many`, `_other`).
3. **`i18n.test.ts`** prüft heute nur Deutsch. Dieselbe Prüfung für Französisch, sonst fallen fehlende Texte unbemerkt auf Englisch zurück.
4. **Menü** (`menu.rs`) kennt nur Deutsch und Englisch: dritte Fassung ergänzen.
5. **KI-Texte:** `ai.rs` kennt Französisch schon. Nur prüfen, ob das Modell brauchbar darin schreibt.
6. **Einstellung „Sprache“** zeigt Français als vollwertige Wahl; den Hinweis auf Englisch in `docs/ui/settings.md` entfernen.
7. **Gleiche Begriffe** wie auf dem iPhone, aus der Liste in Phase 8.

**Fertig, wenn** jede Seite, das Menü und alle Meldungen auf Französisch erscheinen und der Test keinen fehlenden Text findet.

### Phase 9: Navileiste und „Mehr“ (Screen 21)

1. **Vier Einträge:** Aktivitäten, Tageswerte, Verbindungen, Mehr.
2. **„Mehr“** führt zu Zielen, Training, Strecken und Einstellungen. Unter jedem Punkt steht der aktuelle Stand in einer Zeile.
3. **Einstellungen** ziehen von Verbindungen hierher; das Symbol oben rechts in 06 entfällt.
4. **Zurück** führt immer dorthin, woher du kamst. Die Entwürfe zeigen nur den Weg über „Mehr“.
5. Punkte, deren Phase noch fehlt, erscheinen erst mit ihr.

**Fertig, wenn** alle vorhandenen Screens erreichbar sind und jeder Reiter seine Position behält.

### Phase 10: Ziele pflegen und anzeigen (Screens 15, 27, 28)

Ersetzt aus Phase 7b „nur vom Mac zum iPhone“.

1. **Anlegen, ändern, löschen** mit denselben Regeln wie am Desktop (`GoalSpec`, `docs/ui/goals.md`): Distanz, Zeit, Höhenmeter, Anzahl; alle zusammen oder in einer Aktivität; Zeitlimit; Zeitraum; Wiederholen; Start und Ende. Oben steht laufend, wie das Ziel heißt. Vor dem Löschen fragt die App nach.
   - **Keine Vorgaben:** „Neues Ziel“ (27) beginnt leer. Erst die Zielart, dann Wert und Zeitraum; der Knopf ist aktiv, wenn alles angegeben ist. Kein vorgeschlagener Wert, auch nicht bei Schritten. Tippen auf den Wert öffnet die Tastatur.
   - **Ohne Ziele** zeigt 15 den Zustand 33. In 01 bis 03 und 11 bis 13 entfällt der Abschnitt.
2. **Tag als Zeitraum** braucht nichts Neues: Es ist „Anzahl Tage“ mit 1 und Wiederholung.
3. **Schritte** sind eine neue Zielart auf beiden Geräten. Sie kennt keine Sportart und nur Tag, Woche und Monat. Ein Ziel für Schritte setzt keinen Stern an eine Aktivität. Den Stand am Mac liefern die Tageswerte aus Phase 14; bis dahin zeigt der Mac „Stand auf dem iPhone“.
4. **Wo ein Ziel erscheint:**

| Zeitraum des Ziels | Aktivitäten, nur wenn erreicht | Tageswerte, auch unterwegs |
|---|---|---|
| Tag | Tag (03) | Tag (11) |
| Woche | Woche (02) | Woche (12) |
| Monat | Monat (01) | Monat (13) |
| Jahr, mehrere Tage, ohne Zeitraum | nur Stern an der Aktivität | nur in 15 |

5. **Stern:** Bei einem Ziel in einer Aktivität bekommt ihn jede, die es erreicht. Bei einer Summe bekommt ihn die Aktivität, mit der sie voll wurde. In 04 steht dazu, welches Ziel es war.
6. **Abgleich in beide Richtungen:** Jedes Ziel braucht eine Kennung, die auf beiden Geräten gleich ist, und den Zeitpunkt der letzten Änderung. Gelöschte Ziele werden gemerkt. Es gilt dieselbe Regel wie bei Aktivitäten: Die letzte Änderung gewinnt, Löschen schlägt Ändern.
7. **Ohne Mac** funktionieren Ziele vollständig.
8. **Ältere Version auf der Gegenseite:** Ein Ziel mit unbekannter Art wird übersprungen und bleibt erhalten. Heute bricht `goals.dart` bei unbekannten Werten ab.

**Tests:** Beispiele aus den Rust-Tests in `db/goals.rs`, Ziel auf beiden Geräten geändert, auf einem gelöscht, Schritte an Tagen mit Zeitumstellung, Ziel ohne passende Aktivität.

**Fertig, wenn** ein auf dem iPhone angelegtes Ziel am Mac denselben Stand zeigt und umgekehrt.

### Phase 11: Training (Screens 22 bis 26 und 35 bis 37, dazu 01 bis 04)

Regeln wie in `docs/ui/training.md`. Pläne gibt es nur fürs Laufen. Der KI-Coach bleibt am Mac.

**11a: Anzeigen und bewerten**

1. **Abgleich** von Plänen und Einheiten, wie bei den Zielen mit gemeinsamer Kennung und Änderungszeit je Einheit. Ein gelöschter Plan nimmt seine Einheiten mit. Welcher Lauf zu welcher Einheit gehört, wird nicht übertragen, sondern auf beiden Geräten gleich berechnet. Nur deine eigene Zuordnung wird übertragen, mit Quelle und ID der Aktivität.
2. **Zuordnen und bewerten** in Dart nachbauen (`training/matching.rs`): gleicher Tag zuerst, dann ein Tag davor oder danach. Bewertung: wie geplant, teilweise, härter, leichter, verpasst, ausgelassen.
3. **Kalender (01, 02) und Tagesband (03, 04):** Geplante Einheiten haben einen gestrichelten Ring. Gelaufene tragen ihr Zeichen am Tag des Laufs, verpasste am geplanten Tag. Jede Bewertung hat ein eigenes Zeichen, nicht nur eine Farbe. Tage mit geplanter Einheit lassen sich antippen, auch in der Zukunft.
4. **Woche (02)** zeigt die Einheiten der Woche, **Tag (03)** die des Tages.
5. **Aktivität (04):** eigener Abschnitt „Training“. Passt der Lauf, genügt eine Zeile. Weicht er ab, stehen geplante und gelaufene Werte nebeneinander und darunter, woran es lag. Bei Läufen ohne Einheit entfällt der Abschnitt.
6. **Training (22):** Plan mit Phasen, Stand und Tempi, darunter die Wochen zum Blättern. 
   - **Mehrere Pläne (35):** Ab zwei Plänen steht oben eine Zeile zum Wischen, je Plan mit Name und Stand: aktiv, geplant oder beendet. Mit nur einem Plan entfällt sie (22). Beim Öffnen ist der aktive gewählt, sonst der nächste geplante, sonst der neueste, wie am Desktop.
   - **Geplanter Plan (35b):** Start, Phasen, Umfang und die erste Woche. **Beendeter Plan (35c):** Ergebnis, kein „Plan anpassen“.
   - **Archivierte zeigen** ist ein Schalter ganz unten. Archivierte Pläne stehen dann am Ende der Zeile, mit „Wiederherstellen“ statt „Archivieren“. Der Schalter erscheint nur, wenn es archivierte Pläne gibt.
7. **Tageswerte** zeigen kein Training.

**11b: Pflegen**

1. **Einheit (25, 26):** Art, Datum, Distanz, Tempo, Aufbau, Notiz; auslassen, löschen, anderen Lauf zuordnen. Geänderte Einheiten bleiben beim Anpassen des Plans, wie sie sind.
2. **Neuer Plan (24)** in drei Schritten wie am Desktop. Dafür müssen `generator.rs`, `baseline.rs` und `paces.rs` in Dart nachgebaut werden. Das ist der größte Teil dieser Phase.
3. **Hinweise (36, 37)** stehen in Schritt 3 über der Vorschau. Sie warnen nur: „Plan erstellen“ bleibt immer möglich. Regeln und Werte wie am Desktop (`generator.rs`):

| Hinweis | Wann | Knopf führt zu |
|---|---|---|
| Kurzer Plan | weniger Wochen als üblich: 4 Wochen für Distanzen bis 6 km, 6 bis 12 km, 8 bis 25 km, 12 darüber | Schritt 2, Wochen |
| Wenig gelaufen | weniger als die Hälfte von 10, 15, 20 oder 30 km pro Woche, je nach Distanz | – |
| Noch keine Tempi | weder VO2max noch Zielzeit; die Einheiten haben dann nur Distanzen | Schritt 1, Zielzeit |
| Ehrgeizige Zielzeit | sie verlangt eine VO2max mehr als 5 über der jetzigen | Schritt 1, Zielzeit |

   Mehrere Hinweise stehen in dieser Reihenfolge untereinander in einer Karte. „Noch keine Tempi“ und „Ehrgeizige Zielzeit“ kommen nie zusammen vor. Ändert man etwas, wird die Vorschau neu gerechnet.
4. **Plan anpassen, umbenennen, archivieren, löschen.** Läufe und Ziele bleiben beim Löschen.
5. **Auch als Ziel anlegen** nutzt Phase 10 und ist anfangs aus. Auch die Zielzeit ist anfangs leer; die 45:00 im Entwurf sind ein Beispiel.

**Tests:** dieselben Beispiele wie die Rust-Tests von Generator, Tempi und Zuordnung; zwei Läufe an einem Tag, Lauf einen Tag später, Lauf gelöscht, Einheit auf beiden Geräten geändert, Plan über den Jahreswechsel.

**Fertig, wenn** beide Geräte aus denselben Läufen denselben Plan bauen und jede Einheit gleich bewerten.

### Phase 12: Strecken (Screens 29 bis 31, dazu 04 und 05)

Am Desktop heißen Abschnitte „Segmente“. In der App heißt der Bereich „Strecken“, ein einzelner Eintrag „Abschnitt“.

1. **Nur vom Mac zum iPhone:** Abschnitte mit Verlauf, Kennzahlen und allen Versuchen (`route_segments`, `segment_efforts`). Das iPhone sucht nicht selbst nach Durchgängen.
2. **Neue Läufe** bekommen ihre Abschnitte deshalb erst, nachdem der Mac sie erhalten und durchsucht hat, also spätestens beim nächsten Abgleich. Bis dahin entfällt der Block in 04.
3. **Aktivität (04):** Die Abschnitte sind auf der Karte farbig und nummeriert. Darunter stehen Name, Zeit und Platz, für die ersten drei ein Pokal. In 05 liegen sie als Schatten unter der Strecke, weil deren Farbe schon Tempo, Puls oder Höhe zeigt.
4. **Abschnitt (30):** Karte, Höhenprofil, Verlauf der Zeiten und Rangliste. Eine Zeile der Rangliste öffnet die Aktivität. Am Abschnitt selbst lässt sich nichts ändern.
5. **Ohne Mac** steht in 29 der Hinweis aus 31. Nach dem Trennen bleiben die Abschnitte stehen, mit dem Datum des letzten Abgleichs.

**Tests:** Abschnitt mehrfach in einer Aktivität, Abschnitt am Mac gelöscht oder umbenannt, Aktivität gelöscht, Aktivität nur am Mac vorhanden.

**Fertig, wenn** Zeiten und Plätze auf beiden Geräten gleich sind.

### Phase 13: Schuhe und Räder (Screen 32, dazu 04 und 16)

1. **Pflegen** wie am Desktop: Name, bei Rädern freiwillig das Gewicht, „In Gebrauch“. Was nicht mehr in Gebrauch ist, behält seine Kilometer und wird bei neuen Aktivitäten nicht angeboten.
2. **Auswählen in 04:** Schuhe bei Laufen und Gehen, Räder beim Radfahren. Neue Aktivitäten haben keine Angabe.
3. **Kilometer** ergeben sich aus den Aktivitäten und werden nicht übertragen.
4. **Abgleich in beide Richtungen,** auch der Auswahl je Aktivität. Bisher bleibt die Ausrüstung am Mac; das ändert sich. Wechselt eine Aktivität zwischen Rad und Laufen, entfällt die Auswahl wie bisher.
5. **Erstes Abgleichen:** Gleicher Name und gleiche Art gelten als derselbe Eintrag, damit nichts doppelt erscheint.
6. **Gewicht des Rads:** Prüfen, ob die Leistungsberechnung in `splits.dart` es übernehmen soll. Sie rechnet heute mit einem festen Wert.

**Fertig, wenn** ein Wechsel der Schuhe auf dem iPhone am Mac die Kilometer verschiebt und umgekehrt.

### Zu den Phasen 10, 11 und 13: Abgleich

- **ADR-0009 anpassen.** Er legt fest, dass Ziele nur vom Mac kommen, und kennt weder Training noch Abschnitte noch Ausrüstung. Vor dem ersten Code über `/adr` vorschlagen.
- **Eine gemeinsame Lösung** für Kennung, Änderungszeit und Gelöschtes statt drei verschiedener. Am Desktop sind das neue Migrationen am Ende von `MIGRATIONS`; heute haben Ziele, Pläne, Einheiten, Schuhe und Räder nur laufende Nummern, die auf jedem Gerät anders sind.
- **Reihenfolge beim Abgleich:** zuerst Aktivitäten, dann Ausrüstung, Ziele, Training, zuletzt Abschnitte.

### Phase 14: Tageswerte an den Mac schicken

Gegenstück zu Phase D3 in `desktop-screens/IMPLEMENTIERUNGSPLAN.md`. Dort stehen Endpunkt, Tabelle und ADR.

1. **Was:** je Kalendertag Schritte (gesamt und je Stunde), Schlaf mit Beginn und Ende, Ruhepuls, HRV, Gewicht, VO2max. Nur, was Apple Health freigegeben hat.
2. **Wann:** beim normalen Abgleich im WLAN, nach den Aktivitäten. Beim ersten Mal das letzte Jahr, danach die Tage seit dem letzten Abgleich und immer die letzten sieben, weil die Uhr Werte nachliefert.
3. **Zustimmung:** Schalter „Tageswerte an den Mac schicken“ beim Mac unter „Verbindungen“, anfangs aus. Beim Koppeln fragt die App einmal. Ausschalten schickt nichts mehr und fragt, ob die Werte am Mac gelöscht werden sollen.
4. **Richtung:** nur vom iPhone zum Mac. Apple Health bleibt die Quelle.
5. **Ältere Version am Mac:** Kennt er den Endpunkt nicht, überspringt die App den Schritt ohne Fehlermeldung.

**Tests:** erster Abgleich, nachgelieferter Wert, Zeitumstellung, Schalter aus, fehlende Freigabe eines Messwerts, alter Mac.

**Fertig, wenn** jeder Tag am Mac dieselben Zahlen zeigt wie auf dem iPhone.

## 6. Für alle Phasen

- **Texte** auf Englisch, Französisch und Deutsch in `texts.dart` (Phase 8). Die Entwürfe zeigen nur Deutsch. Begriffe wie am Desktop (`de.json`): Verbindungen, Synchronisieren, Tempo, Höhenmeter.
- **Bezeichnung:** Die App sagt heute „Trainings“, der Entwurf und der Desktop „Aktivitäten“. Einheitlich auf „Aktivitäten“ umstellen.
- **Große Schrift und VoiceOver:** Kalendertage und Diagramme brauchen Beschriftungen („24. Dezember, 2 Aktivitäten, neu“). Bei großer Schrift dürfen Wertkacheln umbrechen.
- **Querformat** ist in `Info.plist` erlaubt, aber nicht gestaltet. Entweder sperren oder die Inhalte mittig begrenzen.
- **Vorhandene Tests** suchen nach `ListTile` und festen Texten. Sie werden mit dem jeweiligen Screen angepasst, nicht gelöscht.
- **Logos** von Garmin, Strava, Apple Health und allen weiteren Anbietern: Die Entwürfe nutzen neutrale Symbole. Vor dem Einsatz echter Logos die jeweiligen Markenregeln prüfen.

## 7. Noch nicht gestaltet

- „Was in Apple Health steht“
- Tageswerte ohne Daten oder mit zu wenigen Messwerten
- Jahresziele, archivierte und abgelaufene Ziele
- Training: ein geöffneter archivierter Plan
- Datumsauswahl für Ziele und Einheiten (die von iOS nehmen)
- Die Screens auf Englisch und Französisch
- Verbindungen ohne gekoppelten Mac (der Entwurf stellt ihn nach oben) und ohne Konto
- Anmeldung bei Garmin, Eingabe der Strava-Zugangsdaten
- Verbundener Anbieter: Einstellungen, letzter Abgleich, Fehler, Abmelden
- Auswahl bei vielen Anbietern, mit Suche
- Mac nicht erreichbar, Zugriff verweigert, Synchronisierung fehlgeschlagen
- Quellenangabe auf der Karte
- Erster Start: Zugriff auf Apple Health erlauben
- Auswertung: Zonen im Profil fehlen, Laufband
- iPad und Querformat

## 8. Reihenfolge

1. **Phase 0 bis 3b:** gestaltete App mit Apple Health, ohne Netz und ohne Änderung am Desktop. Erster sinnvoller TestFlight-Stand.
2. **Phase 3d:** Tageswerte. **Phase 3c:** echte Karte. Beide sind voneinander unabhängig.
3. **Phase 4 und 5:** eigenständige App mit Garmin. Erster Stand für andere Tester.
4. **Phase 5b:** Strava, danach weitere Anbieter. Kann neben Phase 6 und 7 laufen.
5. **Phase 5c und 6:** Einstellungen, danach vollständige Auswertung.
6. **Phase 7, 7a und 7b:** Abgleich mit dem Mac, danach Angaben und Ziele.
7. **Phase 8 und 9:** Sprachen, dann Navileiste. Ohne Änderung am Desktop. **Phase 8b** kann jederzeit nebenher laufen.
8. **Phase 10:** Ziele. Mit ihr entsteht der Abgleich, den die folgenden Phasen nutzen.
9. **Phase 13 und 12:** Schuhe und Räder, danach Strecken. Beide sind klein und voneinander unabhängig.
10. **Phase 14:** Tageswerte zum Mac. Geht ab Phase 7, unabhängig von 10 bis 13. Ziele für Schritte am Mac brauchen beide.
11. **Phase 11a, dann 11b:** Training. Größte Phase, deshalb zuletzt.

Bis Phase 5 zeigt der Tab „Verbindungen“ nur Apple Health und den Weg zu „Was in Apple Health steht“.
