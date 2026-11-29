# NXT HR Experience V2
Die eigenständige Anwendung liegt unter /Arbeitsrecht/HR/. Sie nutzt dieselbe NXT-Designsprache und das private, getrennte Schema hrv2 im bestehenden Supabase-Projekt. Die ursprünglichen Anwendungen bleiben unverändert.

- index.html: Einstieg und Links
- play.html: Teilnehmer; ein Browsergerät je Session, Pseudonym möglich
- admin.html: bestehendes Admin-Passwort, neue/alte Sessions, Spielauswahl und Regie
- live.html: öffentliche, moderationsgesteuerte Beameransicht (keine Admin-Daten)
- demo.html: unabhängige, rein lokale Stellenbewertung und Gehaltssimulation
- hr.js: gemeinsame Live-Engine, 2,5-s-Polling, serverseitig validierte Antworten
- config.js: öffentliche Supabase-URL und bereits verwendeter öffentlicher API-Key (kein Service-Key)
- database/hrv2_initial.sql: getrenntes Schema auf Entwicklungsbranch hr-experience-v2

Die Cafeteria-Auswahl hat eine serverseitige Frist von 4 Minuten. Keine Barauszahlung; Steuerinformationen erst bei Lösungsfreigabe. Die Beamer-Ansicht zeigt Ergebnisse erst nach Freigabe, außer die Wörterwolke während der Abstimmung. Einzelne Teilnehmer sehen die neutrale Verteilung nach Abgabe (außer Benefits). Für den Vortrag im Admin-Bereich eine neue Live-Session ohne Demo-Markierung anlegen. Die browserbasierte Gerätekennung ist für Lehrveranstaltungen gedacht, nicht für manipulationssichere Wahlen. Die Demo braucht weder Datenbank noch Admin.

## Finale und Punktesystem
Ein Punkt je korrekter Einzel- oder Teilfrage (9 mögliche Punkte). Gehaltsentscheidung, Wörterwolke und Benefit-Paket sind nicht bewertet. Die letzte gültige Antwort je Frage zählt. Bei Gleichstand teilen sich Teilnehmende den Rang. In der Admin-Regie schließt „Siegerehrung starten“ die Session ab und speichert die Rangliste unveränderlich; alle Live- und Teilnehmeransichten wechseln automatisch zum Finale. Die unabhängige Seite `finale.html` wartet bis zur Freigabe. Konfetti respektiert `prefers-reduced-motion`.
