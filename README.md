# Windows Client Toolkit – Client- und Peripheriemanagement mit PowerShell

[![CI](https://github.com/Luqman1213/windows-client-toolkit/actions/workflows/ci.yml/badge.svg)](https://github.com/Luqman1213/windows-client-toolkit/actions/workflows/ci.yml)

PowerShell-Modul für den Betrieb von Windows-Clients, Thin Clients und Druckern: Softwareverteilung,
Druckerzuordnung inkl. FollowMe-Printing, Patch-Status, Inventar und Hardware-Lifecycle. Dazu ein
technisches Konzept für Client-Architektur, Patch- und Release-Management.

## Funktionen

| Funktion | Aufgabe |
|---|---|
| `Invoke-SoftwareDeployment` | Installiert fehlende oder veraltete Pakete aus einem Manifest (idempotent, `-WhatIf`) |
| `Install-SoftwarePackage` | Stille MSI-/EXE-Installation mit Log und Auswertung der Exit-Codes (0, 3010, 1641, 1618 mit Wiederholung) |
| `Get-InstalledSoftware` | Installierte Software aus der Registry (Erkennungsregel, statt langsamem `Win32_Product`) |
| `Install-LocationPrinter` | Verbindet die Drucker eines Standorts: FollowMe-Warteschlange oder Direktdrucker mit TCP/IP-Port, setzt Standarddrucker |
| `Get-PatchCompliance` | Letzter Patch, Tage seither, ausstehender Neustart, konform ja/nein |
| `Test-PendingReboot` | Neustart ausstehend? (CBS, Windows Update, PendingFileRename) |
| `Get-ClientInventory` | Hardware- und OS-Inventar per CIM; nicht erreichbare Clients als *Offline* statt Abbruch |
| `Get-HardwareLifecycle` | Inventarliste auswerten: Replace / Plan / OK nach Nutzungsdauer pro Gerätetyp |

`scripts/Invoke-DailyClientCheck.ps1` kombiniert Softwareverteilung, Patch-Status und Inventar zu einem
Tagesreport pro Client (z. B. als geplante Aufgabe oder Startskript per GPO).

## Beispiele

```powershell
Import-Module .\src\ClientOps\ClientOps.psd1

# Softwareverteilung prüfen, ohne etwas zu ändern
Invoke-SoftwareDeployment -ManifestPath .\config\packages.json -WhatIf

# Drucker eines Standorts verbinden
Install-LocationPrinter -Location 'Aussenstelle-1' -ConfigPath .\config\printers.csv

# Patch-Status und Inventar
Get-PatchCompliance
Get-ClientInventory -ComputerName PC001, PC002 | Export-Csv .\inventory.csv -NoTypeInformation -Delimiter ';'

# Geräte, die ersetzt oder budgetiert werden müssen
Get-HardwareLifecycle -AssetPath .\config\assets.csv | Where-Object Status -ne 'OK'
```

Alle Funktionen haben eine Hilfe: `Get-Help Install-LocationPrinter -Full`.

## Konfiguration

| Datei | Inhalt |
|---|---|
| `config/packages.json` | Pakete mit Version, Installationsparametern und Erkennungsregel |
| `config/printers.csv` | Drucker pro Standort (FollowMe oder Direkt, Server, IP, Treiber, Standard) |
| `config/assets.csv` | Inventarliste mit Gerätetyp und Kaufdatum |

CSV-Dateien mit Semikolon, damit sie direkt in Excel (Schweizer Einstellungen) geöffnet werden können.

## Tests

20 Pester-Tests laufen bei jedem Push in GitHub Actions auf **Windows PowerShell 5.1 und PowerShell 7**,
dazu PSScriptAnalyzer. Die Tests ersetzen Systemaufrufe (CIM, Registry, Drucker, Installer) durch Mocks
und prüfen u. a.:

* Exit-Code 3010 → Neustart nötig, 1618 → Wiederholung, 1603 → Fehler
* Softwareverteilung überspringt aktuelle Pakete und installiert nur fehlende/veraltete
* Drucker werden nicht doppelt angelegt; `-WhatIf` ändert nichts
* Nicht erreichbare Clients brechen das Inventar nicht ab
* Lifecycle-Status Replace / Plan / OK

```powershell
Install-Module Pester -MinimumVersion 5.5.0 -Scope CurrentUser
Invoke-Pester -Path .\tests -Output Detailed
```

## Konzept

[`docs/Konzept_Client-Management.md`](docs/Konzept_Client-Management.md): Client-Architektur (Windows-Clients,
Thin Clients mit Citrix, Drucker), Softwareverteilung, Patch-Ringe, Release-Management, Druckkonzept mit
FollowMe, Hardware-Lifecycle und Betrieb.

---

## English summary

PowerShell module for Windows client and peripheral management: idempotent software deployment with
exit-code handling, printer rollout per location (FollowMe pull printing and direct TCP/IP printers),
patch compliance and pending-reboot checks, CIM inventory, and hardware lifecycle planning. Tested with
20 Pester tests on Windows PowerShell 5.1 and PowerShell 7 in GitHub Actions; includes a German technical
concept for client architecture, patch rings and lifecycle management.
