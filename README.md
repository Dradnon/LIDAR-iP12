# LiDAR Fenster

Kleine native iPhone-App für eine Live-Punktwolke aus ARKit-Tiefendaten. Zielgerät ist das iPhone 12 Pro mit LiDAR und iOS 16 oder neuer.

## Funktionen

- Live-Kameraansicht mit räumlich verankerten Punkten
- Einstellbare Einzelfarbe oder nach Entfernung gefärbte Punkte (nah rot, mittig grün, fern blau)
- Lebensdauer von 0,3 bis 30 Sekunden oder Behalten bis zum Punktlimit
- Drei Punktgrößen und ein Limit von 10.000 bis 100.000 Punkten
- Aufnahmebereich von 0,5 bis 5 Metern
- Abschaltbare zusätzliche Tiefenglättung und Qualitätsfilter
- Foto der Ansicht mit Punktwolke und Videoaufnahme über die iOS-Aufnahmefunktion
- Einstellungen werden lokal auf dem iPhone gespeichert

Die Punktwolke bleibt für die aktuelle AR-Sitzung im Arbeitsspeicher und wird bei App-Unterbrechung geleert. Foto und Video bleiben wie gewohnt in der iOS-Fotomediathek. Es gibt keinen Account, keine Werbung, kein Abo und keine eigene Netzwerkübertragung. Ein Export als 3D-Datei ist noch nicht enthalten.

## Was die App misst

Die App verwendet die Tiefenkarte, die ARKit aus der iPhone-Kamera und dem LiDAR-System bereitstellt. Sie greift nicht auf einzelne rohe Laserimpulse zu. Auch im Modus ohne zusätzliche Glättung sind die Tiefendaten bereits von Apple verarbeitet. Für eine flüssige Darstellung wird die Punktmenge ausgedünnt und ungültige Tiefe wird verworfen. Die Funktion entspricht grundsätzlich Apples [ARKit-Punktwolkenbeispiel](https://developer.apple.com/documentation/arkit/displaying-a-point-cloud-using-scene-depth).

Wiederholte Messungen derselben Fläche erzeugen weitere Punkte. Die Punkte werden nicht zu einem sauberen Oberflächenmodell verschmolzen. Bei Erreichen des Limits werden die ältesten Punkte entfernt. Die Reichweite hängt von Licht, Oberfläche, Bewegung und ARKit-Tracking ab.

## GitHub Actions: iOS-App bauen

Das Repository enthält `scripts/build-unsigned.sh` und `.github/workflows/build-ios.yml`. Der Workflow wird bei jedem Push auf `main` sowie manuell über **Actions → iPhone-App bauen → Run workflow** gestartet. Er baut auf einem macOS-Runner mit Xcode und stellt ein Artefakt namens `LidarFenster-iPhone` bereit.

Das Artefakt enthält eine **unsignierte IPA**. Sie ist gebaut, aber noch nicht direkt installierbar. Dafür muss sie mit einem Apple-Entwicklerkonto signiert werden. Mit einem kostenlosen Account ist eine lokale Installation mit einem Sideload-Werkzeug möglich; die Signatur muss regelmäßig erneuert werden. Für TestFlight-Verteilung ist eine bezahlte Apple-Developer-Mitgliedschaft erforderlich.

Der aktuelle Workflow benötigt keine Apple-Zugangsdaten oder Repository-Secrets. Das Artefakt wird 14 Tage aufbewahrt. Bei einem öffentlichen Repository ist auch der Quellcode öffentlich. Keine Passwörter, Schlüssel oder persönlichen Zertifikate in dieses Repository einchecken.

## Projektdateien

- `LidarFenster/PointCloud.swift`: Tiefenwerte in räumliche Punkte umrechnen und darstellen
- `LidarFenster/ScannerViewController.swift`: AR-Sitzung, Kamera, Fotos und Video
- `LidarFenster/SettingsViewController.swift`: Einstellungen
- `LidarFenster/ScanSettings.swift`: lokale Konfiguration
- `LidarFenster.xcodeproj`: Xcode-Projekt
- `scripts/build-unsigned.sh`: Xcode-Build und IPA-Paket auf macOS
- `.github/workflows/build-ios.yml`: automatischer Build auf GitHub

## Entwicklungsstatus

Der Quellcode und das Xcode-Projekt sind angelegt. Der Build auf GitHub Actions ist der erste echte Xcode-Compilerlauf. Vor einer Nutzung müssen Build und Installation auf dem iPhone 12 Pro erfolgreich sein; Darstellung, Punktlage, Leistung und Videoaufnahme müssen am Gerät geprüft werden.
