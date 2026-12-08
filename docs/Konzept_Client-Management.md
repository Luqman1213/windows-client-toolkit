# Konzept: Client- und Peripheriemanagement

Kurzkonzept für den Betrieb von Windows-Clients, Thin Clients und Druckern in einer Organisation mit
mehreren Standorten (z. B. Spital mit Aussenstellen). Es beschreibt, wie die Skripte dieses Repositorys
in den Betrieb eingebunden werden.

## 1. Client-Architektur

| Gerätetyp | Einsatz | Verwaltung |
|---|---|---|
| Windows-Client (Desktop, Laptop) | Arbeitsplätze mit lokalen Anwendungen, mobile Mitarbeitende | Active Directory, Group Policies (GPO/GPP), Softwareverteilung |
| Thin Client | Stationen, Empfang, gemeinsam genutzte Arbeitsplätze; Anwendungen über Citrix | zentrales Management (z. B. IGEL UMS), Profile pro Standort |
| Drucker / Multifunktionsgeräte | FollowMe-Druck (Pull-Printing mit Badge) als Standard, Direktdrucker für Spezialfälle (Etiketten) | Druckserver, Treiber zentral, Zuordnung pro Standort |

Grundsatz: so viel wie möglich zentral und standardisiert, damit ein Arbeitsplatz bei einem Defekt in
kurzer Zeit ersetzt werden kann.

## 2. Softwareverteilung

* Pakete liegen auf einem zentralen Share, beschrieben in einem **Manifest** (`config/packages.json`) mit
  Version und Erkennungsregel.
* `Invoke-SoftwareDeployment` installiert nur, was fehlt oder veraltet ist (idempotent), still und mit Log.
* Exit-Codes werden einheitlich ausgewertet: 0 = OK, 3010/1641 = Neustart nötig, 1618 = erneuter Versuch,
  alles andere = Fehler im Log und im Tagesreport.
* Ausführung per geplanter Aufgabe oder Startskript (GPO); in einer grösseren Umgebung über ein
  Verteilungssystem (z. B. MECM/Intune) mit denselben Paketen und Erkennungsregeln.

## 3. Patch- und Release-Management

| Ring | Geräte | Zeitpunkt nach Patch Tuesday |
|---|---|---|
| Pilot | IT-Team, Testgeräte | Tag 1–3 |
| Ring 1 | ca. 10 % der Clients aus allen Abteilungen | Tag 4–7 |
| Ring 2 | alle übrigen Clients | ab Tag 8 |
| Kritische Geräte | Geräte im klinischen Einsatz | im abgesprochenen Wartungsfenster |

`Get-PatchCompliance` meldet pro Client den letzten Patch, ausstehende Neustarts und den Status.
Ein Client ist konform, wenn der letzte Patch höchstens 35 Tage alt ist und kein Neustart aussteht.
Neue Software-Versionen durchlaufen dieselben Ringe (Release-Management).

## 4. Drucker

* Standard ist die **FollowMe-Warteschlange** des Standort-Druckservers: ein Drucker für alle, Ausdruck
  erst am Gerät nach Anmeldung (Datenschutz für Patientendaten).
* Direktdrucker nur, wo nötig (Etikettendrucker, Empfang).
* Zuordnung pro Standort in `config/printers.csv`; `Install-LocationPrinter` verbindet die Drucker
  idempotent und setzt den Standarddrucker.

## 5. Hard- und Software-Lifecycle

| Gerätetyp | Nutzungsdauer |
|---|---|
| Laptop | 4 Jahre |
| Desktop | 5 Jahre |
| Drucker | 6 Jahre |
| Thin Client | 7 Jahre |

`Get-HardwareLifecycle` wertet die Inventarliste aus: **Replace** (Nutzungsdauer erreicht),
**Plan** (endet in den nächsten 12 Monaten, für Budget und Bestellung) oder **OK**. Ersatzgeräte werden
aus dem IT-Lager bereitgestellt, die Bestellung erfolgt rechtzeitig über das Bestellmanagement.

## 6. Betrieb und Support

* Tagesreport (`scripts/Invoke-DailyClientCheck.ps1`) als Grundlage für Incident- und Changemanagement.
* 1st/2nd-Level: Logs unter `%ProgramData%\ClientOps\Logs` auf jedem Client.
* Änderungen an Paketen, Druckerzuordnung und Konzept über Git nachvollziehbar (Changemanagement).
