# Personal Assistant 0.7.0 — iPhone, dwie możliwości instalacji

Wydanie źródłowe. Nie ma jeszcze zbudowanego ani przetestowanego IPA.
Dwa warianty mogą używać tego samego konta synchronizacji co Windows, ale mają
oddzielne lokalne bazy. Dane wprowadzone bez synchronizacji lub kopii nie przechodzą
automatycznie z jednej instalacji do drugiej.

## A. Wersja natywna IPA (bez abonamentu; automatyczna próba odnowienia)

Nie potrzebujesz własnego Maca. Darmowy Apple Account pozwala na prywatny podpis
przez AltStore Classic; profile wygasają po 7 dniach. To ograniczenie Apple,
nie jest możliwe zniesienie go w kodzie Asystenta. AltStore próbuje odnowić
podpis w tle, ale iOS nie gwarantuje wykonania tej czynności na czas.

### Jednorazowe przygotowanie budowania

1. Na GitHub utwórz repozytorium i umieść w nim **same źródła** z tego ZIP-a
   (zawartość folderu PersonalAssistant_Mobile, wraz z ukrytym .github).
   Na standardowych runnerach GitHub Actions publiczne repozytorium ma darmowy
   czas macOS; w prywatnym repo obowiązuje limit planu i opłaty po jego zużyciu.
   Nie podawaj metody płatności, jeżeli chcesz uniknąć opłat; kontroluj limity
   w Settings → Billing. **Publiczne repo oznacza publiczny kod**. Jeżeli wolisz
   prywatny kod, użyj prywatnego repo i dostępnego limitu albo osobnego Maca.
   Nie publikuj bazy, loginów, tokenów Firebase, haseł, kopii .pab ani klucza
   Androida. Nie dodawaj danych osobowych do kodu. Nie trzeba dodawać sekretów
   do Actions do utworzenia niepodpisanego IPA.
2. W Actions wybierz "Build iPhone IPA" → Run workflow (aktualny stabilny
   Flutter z obsługą UIScene, macOS na GitHub). Workflow generuje projekt iOS,
   uruchamia analizę i testy Dart, buduje wersję release dla fizycznego iPhone'a,
   bez podpisywania, pakuje Runner.app do Payload/ i zwraca artefakt
   PersonalAssistant-iOS-unsigned. Gdy budowanie nie przejdzie, nie powstanie IPA.
3. Pobierz artefakt ZIP, rozpakuj. W środku będzie PersonalAssistant.ipa,
   który **musi zostać podpisany** przez AltStore. Nie otwiera się jako zwykły
   instalator z aplikacji Pliki. Nie używaj nieznanych usług podpisujących.

### Instalacja i automatyczne odświeżanie

1. Na własnym Windowsie pobierz AltServer wyłącznie z oficjalnej strony
   https://altstore.io oraz wymagane przez jego instrukcję iTunes i iCloud.
   Oficjalny poradnik:
   https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows
2. Podłącz iPhone kablem USB, zatwierdź zaufanie, w iTunes włącz synchronizację
   Wi-Fi, w AltServer wybierz Install AltStore i urządzenie. Samodzielnie zaloguj
   się swoim Apple Account w oficjalnym programie. Możesz użyć osobnego
   darmowego konta Apple do podpisywania. Nie wpisuj haseł do czatu.
3. W razie potrzeby na iPhonie w ustawieniach zaakceptuj własny profil
   deweloperski i włącz Tryb deweloperski (iOS 16+).
4. Przenieś przygotowany IPA do Plików w iPhonie. W AltStore Classic → My Apps
   użyj przycisku + i wybierz plik. AltServer musi działać na tym samym Wi-Fi lub
   podczas połączenia USB. Gotowy Asystent pojawi się na ekranie głównym.
5. Uruchom AltServer normalnie. Ustaw uruchamianie wraz z Windowsem. Jeśli nie
   masz włączonego autostartu, w tym pakiecie jest
   Wlacz_Autostart_AltServer.bat: tworzy wyłącznie skrót w Autostarcie aktualnego
   użytkownika, nie instaluje programu i nie wymaga uprawnień administratora.
   Sposób alternatywny: użyj własnego ustawienia startu AltServer.
6. Pozostaw AltServer działający, komputer włączony i iPhone w tej samej sieci
   Wi-Fi przynajmniej okresowo. Pozwól AltStore na odświeżanie aplikacji w tle.
   Nie wyłączaj AltStore zawsze z listy aplikacji w przełączniku. AltStore
   podejmuje próbę automatycznego odświeżenia podczas tygodnia i zwykle nie
   wymaga klikania. W My Apps sprawdzaj pozostałe dni. Gdy automat zawiedzie,
   wybierz Refresh All przed upływem terminu. W razie problemu podłącz USB.
   Gdy podpis wygaśnie, odnów AltStore przez AltServer bez kasowania danych
   i ponownie odśwież aplikację. Nie usuwaj aplikacji bez kopii zapasowej.
7. Nowa wersja kodu (aktualizacja) to osobny proces: pobierz nowszy IPA, wybierz
   go w AltStore przy tym samym Apple Account i nie zmieniaj identyfikatora
   aplikacji. Odnawianie podpisu nie pobiera nowych wersji automatycznie.
   Androidowy updater APK nie jest instalatorem iOS.

Aktualizacja z oficjalnej instrukcji AltServer:
https://faq.altstore.io/altstore-classic/altserver

**Ograniczenia darmowego natywnego iOS:** limit aplikacji Apple, okresowe
odświeżenie, zgodność kluczy/identyfikatora po ponownym podpisaniu. W tej kompilacji
nie ma iOS WidgetKit/App Groups, powiadomień push ani ciągłej synchronizacji po
zamknięciu. Są przygotowane: Face ID przez local_auth i PIN, skaner z Apple
Vision (język polski jeżeli obsługiwany przez system), aparat, lokalne
przypomnienia (do 60 najbliższych, zależne od ustawień systemu), SQLite,
dotychczasowe moduły i synchronizacja. iOS nie blokuje zwykłych zrzutów ekranu,
tylko zasłania podgląd przełącznika aplikacji w trybie prywatności. Nie
zweryfikowano jeszcze działania na urządzeniu, w tym Keychain po podpisaniu,
OCR, powiadomień, blokady, odzyskiwania po odnowieniu podpisu i eksportu.
Ustawienia systemowego iCloud mogą wpływać na kopie danych telefonu.

## B. Wersja PWA — bez odnawiania, bez instalatora IPA

PWA działa z ikoną na ekranie iPhone'a lub jako strona w przeglądarce.
Nie wymaga AltStore, Maca ani konta deweloperskiego Apple.

### Jednorazowe hostowanie za darmo

- GitHub Pages jest dostępne w publicznych repozytoriach na GitHub Free.
  W repo z samego kodu wybierz Settings → Pages → Source: GitHub Actions.
  W Actions uruchom "Publish Personal Assistant PWA". Po wdrożeniu otwórz
  adres pokazany przez GitHub Pages (HTTPS). Workflow publikuje wyłącznie pwa/,
  nie cały projekt i nie dane. Nie aktywowano publikacji w Twoim imieniu.
- Jeżeli nie chcesz publikować pozostałych źródeł, możesz stworzyć osobne
  publiczne repo zawierające tylko pliki z pwa/ w głównym folderze, w Pages
  wybrać Deploy from a branch → main / (root). Nie dodawaj plików z danymi.
- Strona i kod są publicznie dostępne, jednak rekordy użytkownika pozostają
  w lokalnym IndexedDB przeglądarki i opcjonalnie w jego własnym Firebase po
  zaszyfrowaniu. Nie są przekazywane do GitHub Pages. Właściciel hostingu może
  zmienić kod strony, dlatego publikuj we własnym, zabezpieczonym repozytorium,
  nie na nieznanej domenie.
- Warunki bezpłatnych usług mogą zmieniać się. Firebase wykorzystuj na
  darmowym planie Spark, bez rozliczeń; po wykorzystaniu limitu synchronizacja
  może chwilowo przestać działać, ale dane lokalne pozostają.

### Instalacja na iPhonie

Otwórz adres HTTPS w Safari → przycisk udostępniania → Do ekranu początkowego
→ Otwieraj jako aplikację internetową (jeśli jest dostępne) → Dodaj.
Po pierwszym wczytaniu i zapisaniu zasobów przez service workera uruchamiaj
ikoną Asystenta. Nie trzeba odnawiać podpisu.
Jeśli zmienisz domenę lub ścieżkę, może powstać inna lokalna baza. Zachowuj kopie.
Przeglądarka może usunąć dane witryny np. na żądanie użytkownika lub przy
problemach z miejscem. Nie traktuj jej jako jedynego miejsca przechowywania danych.

### Aktualizacje

Przy nowym wydaniu zwiększ numer wersji cache w pwa/sw.js i wersję w interfejsie,
uruchom ponownie Publish Personal Assistant PWA. Service worker pobiera
i sprawdza komplet plików w tle. Nowy kod aktywuje się po zamknięciu poprzednich
kart lub po wybraniu Zaktualizuj aplikację na pulpicie. Baza IndexedDB nie jest
usuwana przez aktualizację powłoki. W razie potrzeby w Ustawieniach wybierz
Sprawdź aktualizację PWA. Brak ręcznego pobierania IPA i brak odnawiania.

### Co działa w przygotowanym kodzie PWA

- Pulpit, wybór modułów, motyw, ulubione, wyszukiwanie, kosz.
- Lokalna edycja kalendarza, zadań, notatek, przypomnień, zakupu, budżetu,
  płatności, grafiku, zakładek, dziennika, kontaktów, studiów, pojazdów i podróży.
- Stałe opłaty i oszczędności: podgląd z synchronizacji. Ich pełna edycja,
  cykliczne naliczanie, harmonogramy i zarządzanie celami dostępne w natywnej
  aplikacji/Windows. Nie są automatycznie generowane w PWA.
- Lokalne zdjęcia przypisane do wpisów, bez automatycznego OCR i skanera.
- PIN opcjonalny (solony PBKDF2, blokada interfejsu, nie szyfrowanie bazy),
  maskowanie kwot, zaszyfrowany eksport/import .pab. PWA blokuje import kopii
  zawierającej skany, zamiast niejawnie je usuwać.
- Synchronizacja zaszyfrowanych rekordów v1 z tym samym Windows/Firebase
  (REST, aktualizacja warunkowa, jawne konflikty, brak nadpisywania ich
  bez wyboru). Najpierw skonfiguruj Windows, potem wpisz te same dane w PWA.
  Tokeny i klucz są tylko w pamięci otwartej sesji; po przeładowaniu lub
  zamknięciu trzeba ponownie nawiązać połączenie. Nie ma automatycznego
  logowania do Firebase po restarcie PWA. Zdjęcia zostają lokalnie.
- Przypomnienia widoczne na pulpicie po otwarciu, opcja odłożenia i oznaczenia.
  Bez powiadomień w tle, bez Face ID i natywnych widżetów. Bez automatycznego
  naliczania kolejnych powtórzeń przypomnień. E-mail: strony dostawców i otwarcie systemowego klienta poczty; AI: linki zewnętrzne.
- Wymagany współczesny Safari z IndexedDB, Service Worker i WebCrypto
  oraz HTTPS; lokalny test na localhost jest możliwy na komputerze.

### Weryfikacja

```sh
node --test pwa-tests/protocol.test.mjs
```
Testy w tym środowisku przeszły: rzeczywisty wektor kryptograficzny Windows,
tryby konfliktów, grafik nocny, szyfrowana kopia i błędne hasło. Skrypt
pwa-tests/browser_test.py zawiera test zapisu, PIN, ulubionych, wyszukiwania,
kopii i otwarcia offline; wymaga Python + Playwright i działającego Chromium.
Tu nie udało się uruchomić Chromium. Weryfikacja iOS/Safari/Firestore na
prawdziwym urządzeniu, podpis i instalacja pozostają do wykonania.

Źródła:
- https://docs.flutter.dev/release/breaking-changes/uiscenedelegate
- https://docs.github.com/en/actions/reference/runners/github-hosted-runners
- https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages
- https://developer.apple.com/help/account/basics/about-your-developer-account/

Rejestr urządzeń 0.5.0 wymaga jednorazowego dodania reguł Firestore.
Instrukcja: URZADZENIA.md. Dotychczasowe sposoby instalacji pozostają bez zmian.

Wersja 0.6.0 dodaje widżety wewnątrz aplikacji (również PWA),
centrum diagnostyki i ustawienia synchronizacji. Szczegóły: DIAGNOSTYKA.md.
