# Party Battle • Wordplay 0.1

Πρώτη υλοποίηση σε Flutter με ελληνικό περιβάλλον. Standalone σε μία συσκευή, δύο ομάδες, 96 κάρτες, ανθρώπινος κριτής. Το ιστορικό μένει στη μνήμη μέχρι να κλείσει η εφαρμογή. Μόνο το content/el/wordplay.json περιλαμβάνεται στο build. Τα υπόλοιπα παιχνίδια, Tournament, LAN, TV, Smart Judge και Android εκκρεμούν.

## Τοπική δοκιμή στα Windows

Από τη ρίζα του έργου με Flutter 3.50.4 και Dart 3.14.4. Η πρώτη γραμμή ισχύει για την τρέχουσα συνεδρία PowerShell.

```powershell
$env:Path="$HOME\develop\flutter\bin;"+$env:Path
flutter pub get
flutter analyze
flutter test
flutter build web --release --no-web-resources-cdn
node tool/preview.mjs
```

[Άνοιγμα τοπικής προεπισκόπησης](http://127.0.0.1:7357). Αν ο server είναι ήδη ενεργός, αρκεί ανανέωση μετά το build. Ο server ακούει μόνο στον ίδιο υπολογιστή.

## iOS 16+

Σε Mac ακολουθήστε την [εγκατάσταση Xcode για Flutter](https://docs.flutter.dev/platform-integration/ios/setup). Από τη ρίζα εκτελέστε flutter pub get, open -a Simulator, flutter devices και flutter run -d με το αναγνωριστικό του simulator. Για συσκευή επιλέξτε signing team στο ios/Runner.xcworkspace και επιβεβαιώστε το προσωρινό bundle ID gr.partybattle.app.
