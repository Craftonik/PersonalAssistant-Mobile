# Aktualizacje Personal Assistant Mobile — Android

Mechanizm w wersji 0.3.1. **Bez własnego serwera i bez abonamentu.** Wykorzystuje
publiczne zasoby GitHub Releases (nie wymaga tokena w aplikacji ani logowania na
GitHub z telefonu). Wysłanie APK do publicznego wydania oznacza, że każdy znający
adres może go pobrać. Kod aplikacji może pozostać lokalny; publiczne repozytorium
dystrybucyjne może zawierać tylko README i wydania. Nie publikuj danych prywatnych,
plików .pab, konfiguracji z sekretami, kluczy podpisu, haseł ani baz SQLite.
GitHub i Android mogą zmienić warunki lub zasady dystrybucji w przyszłości.
W tym wydaniu nie utworzono ani nie opublikowano repozytorium na koncie użytkownika.

## Jednorazowe przygotowanie na własnym komputerze

1. Przygotuj Flutter i Android SDK zgodnie z INSTRUKCJA.md. Uruchom
   Przygotuj_projekt.bat, aby wygenerować folder Android i uruchomić testy.
2. Przygotuj **własny trwały klucz podpisywania**. Pierwszą normalną wersję APK
   zbuduj już tym kluczem, nie kluczem debug. Jeśli istnieje zainstalowana
   wersja podpisana kluczem debug, nowy klucz nie może jej nadpisać.
   Wyeksportuj kopię danych przed ewentualnym przejściem na własny klucz.
   Nie odinstalowuj starej wersji bez sprawdzonej kopii i hasła.
3. W terminalu z dostępem do Java keytool (zwykle w JBR Android Studio) wykonaj
   poniższe polecenie **tylko raz**, podając własne hasła w interaktywnych pytaniach.
   Wybierz istniejący prywatny folder poza repozytorium, np. C:/PA-private:
   ```bat
   keytool -genkeypair -v -keystore C:/PA-private/personal-assistant.jks -storetype JKS -keyalg RSA -keysize 3072 -validity 10000 -alias pa
   ```
   Zachowaj bezpieczną dodatkową kopię pliku klucza i osobno hasła. Nie generuj
   nowego klucza przy każdej wersji.
4. W utworzonym folderze android stwórz prywatny plik key.properties (nie udostępniaj):
   ```properties
   storeFile=C:/PA-private/personal-assistant.jks
   storePassword=TU_WLASNE_HASLO_MAGAZYNU
   keyAlias=pa
   keyPassword=TU_WLASNE_HASLO_KLUCZA
   ```
   W Windows używaj ścieżek z ukośnikami / lub podwójnymi \\.
5. Uruchom Buduj_Wydanie.bat. Skrypt przeprowadzi analizę i testy, zbuduje release
   z własnym kluczem i pokaże tag, plik dist/PersonalAssistant.apk oraz SHA-256.
   Nie publikuj pliku z Buduj_APK.bat (to debug do testów). Przed publikacją
   sprawdź podpis w Android SDK poleceniem apksigner verify --print-certs
   dist/PersonalAssistant.apk i porównaj odcisk certyfikatu z poprzednim wydaniem.
6. Zaloguj się do własnego konta GitHub i utwórz oddzielne publiczne repozytorium
   dystrybucyjne z README. W Releases wybierz Create a new release, wpisz tag
   odpowiadający kompilacji, np. **v0.3.1+4**. Załącz plik o dokładnej nazwie
   **PersonalAssistant.apk**. Dodaj opis zmian i opublikuj jako stabilne wydanie
   (nie draft, nie prerelease). GitHub API publikuje rozmiar i digest sha256
   zasobu; jeśli digest nie jest dostępny, updater odrzuci pakiet.
7. Pierwszy APK z własnym kluczem zainstaluj ręcznie. W aplikacji wejdź w
   Ustawienia → Aktualizacje. Wpisz nazwę repozytorium w formacie właściciel/repo
   i wybierz Zapisz źródło i sprawdź. Od tej pory nie wpisujesz adresu ponownie.

## Publikacja następnych wersji

- Zwiększ wersję i numer kompilacji w pubspec.yaml, np. 0.3.2+5.
  Numer po + musi wzrosnąć przy każdym wydaniu. Używaj tego samego identyfikatora
  aplikacji pl.personalassistant.personal_assistant oraz tego samego klucza.
- Buduj_Wydanie.bat → dodaj nowy stabilny release v0.3.2+5 → załącz APK i opis.
  Nie nadpisuj opublikowanego pakietu; zrób nowy release z nowym tagiem i kodem.
- Telefon sprawdza GitHub przy uruchomieniu, odblokowaniu lub wznowieniu aplikacji
  maksymalnie co 24 godziny. Można uruchomić sprawdzanie ręcznie. Powiadomienia
  systemowe są wysyłane, jeśli zostały włączone i Android na nie zezwala.
- Wybierz Pobierz aktualizację, następnie Instaluj aktualizację. Domyślna
  kopia przed aktualizacją korzysta z istniejącego hasła automatycznych kopii
  (jeżeli ustawiono), inaczej prosi o hasło. Kopia before-update.pab jest lokalna.
  Jeśli kopia nie powstanie, instalacja zostanie przerwana. Kopię ważnych danych
  warto też wyeksportować poza aplikację.
- Android może poprosić o pozwolenie instalowania z tego źródła. Po powrocie
  ponownie wybierz Instaluj i potwierdź systemowy ekran instalacji. Nie ma
  automatycznej instalacji bez zgody ani wymuszania obejścia zabezpieczeń.
- Pakiet zachowuje bazę i ustawienia przy zwykłej aktualizacji o tym samym
  identyfikatorze i podpisie. System może usunąć proces podczas instalacji.
  Po ponownym otwarciu widoczna jest nowa, rzeczywista wersja pakietu.
- Wymóg Wi-Fi jest sprawdzany przed i w trakcie transferu (co około sekundę);
  połączenie VPN lub Wi-Fi bez walidacji może przerwać pobieranie. Mały fragment
  może zostać przesłany przez sieć komórkową przy przełączaniu interfejsów.
  Nie ma automatycznego pobierania w tle ani wznawiania częściowego transferu.

## Zabezpieczenia

HTTPS i lista dozwolonych domen przekierowania; odczyt wyłącznie stabilnego
wydania GitHub; limit 1 MiB metadanych i 300 MiB APK; zgodność rozmiaru i SHA-256;
porównanie identyfikatora aplikacji, wersji i kompletu certyfikatów podpisujących
z aktualnie zainstalowanym pakietem; końcowa weryfikacja przez instalator Androida.
Metadane i APK nie zawierają danych asystenta. Nie używamy tokena GitHub.
Zabezpieczenie aktualizacji zależy od bezpiecznego przechowania klucza podpisu;
nie publikuj go. Rotacja klucza podpisu nie jest obsługiwana przez ten mechanizm.
Aplikacja nie pobiera ani nie instaluje starszego APK. Samo SHA-256 nie zastępuje
podpisu aplikacji.

## Testy do wykonania na telefonie po powrocie

- Zbudować 0.3.1 i 0.3.2 z identycznym kluczem, nowszy umieścić w repozytorium.
- Utworzyć notatkę, skan, ustawić PIN, moduły i automatyczną kopię. Sprawdzić
  informację o nowej wersji, postęp, kopię, instalację i zachowanie wszystkich
  danych oraz ustawień. Przetestować kopię także bez wcześniej ustawionego hasła.
- Sprawdzić odrzucenie APK z innym kluczem, innym ID, niespójną wersją,
  inną sumą, brakującym dig­est, starszą kompilacją lub nieprawidłowym adresem.
- Sprawdzić anulowanie pobrania, brak internetu, brak miejsca, utratę Wi-Fi,
  odmowę uprawnienia, rezygnację z instalacji, pominięcie wersji, ponowne
  uruchomienie i dostępność pobranego APK, błąd tworzenia kopii.
- Uruchomić flutter analyze, flutter test i test na fizycznym Androidzie.
  W obecnym środowisku nie ma Flutter/Android SDK ani PowerShell, więc
  instalacja i scenariusze urządzenia nie zostały jeszcze wykonane.

Dokumentacja:
- https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases
- https://docs.github.com/en/rest/releases/assets
- https://docs.flutter.dev/deployment/android
- https://developer.android.com/reference/android/content/pm/PackageManager#canRequestPackageInstalls()
