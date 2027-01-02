# Personal Assistant Mobile — zmiany

## 0.8.0 (02.01.2027) — natywna

- Kalendarz i grafik: dzień, tydzień, miesiąc, skok do daty, dzisiaj, filtr modułu,
  wydarzenia wielodniowe i zmiany nocne. Suma czasu pracy według dnia rozpoczęcia.
- Wyszukiwanie lokalne bez polskich znaków, wszystkie słowa, filtr modułu,
  ulubionych, statusu i daty, sortowanie wyników. Obejmuje lokalne skany.
- iOS: jednorazowa konfiguracja źródła GitHub Releases, sprawdzanie wydań,
  powiadomienie na pulpicie, pobranie IPA przez przeglądarkę i ręczny podpis
  w AltStore. Osobna opcja przygotowania szkicu wydania w GitHub Actions.
- Bez zmian protokołu, bazy, Firebase, plików PWA i workflow publikacji PWA.
- Testy Dart i kompilacja IPA wymagają uruchomienia workflow na GitHubie;
  plik aktualizacji zawiera kod źródłowy, nie skompilowane IPA.

## 0.7.0 (01.01.2027)

- Natywne tworzenie, wysyłanie przez SMTP z bezpośrednim TLS i AUTH
  PLAIN/LOGIN, DW/UDW, odpowiedzi z cytatem, przekazywanie tekstu i załączniki.
- Opcjonalna konfiguracja SMTP i przycisk ustawień serwerów Gmail; dotychczasowe
  konta nadal działają jako IMAP bez wysyłania. OAuth/STARTTLS jeszcze nieobsługiwane.
- Limit 8 MiB/10 załączników wychodzących, 5 MiB wiadomości przychodzącej;
  eksport pojedynczego załącznika z potwierdzeniem, ochrona przed wstrzyknięciem
  poleceń, nagłówkami UDW i niepewną powtórną wysyłką.
- Blokada i prywatność unieważniają otwarty podgląd/szkic. Nie zapisujemy
  szkiców lokalnie, pliki eksportowane świadomie pozostają poza aplikacją.
- PWA: otwarcie systemowego klienta poczty lub strony dostawcy.
- Protokół synchronizacji i struktura bazy bez zmian. Nie dodano płatnych usług.
- Dodano testy Dart MIME/SMTP, lecz nie uruchomiono Flutter ani prób z kontem
  pocztowym. Nie ma skompilowanych APK/IPA w tym wydaniu.

## 0.6.0 (01.01.2027)

- Centrum diagnostyki, lokalne liczniki/statusy, odczyt SQLite quick_check,
  raport bez danych logowania; odpowiednik PWA z walidacją rekordów.
- Interwały 5 i 15 min, grupowanie zapisów, zatrzymanie automatu poza
  pierwszym planem i ograniczone odświeżania rekordów, planów i kopii.
- Filtr modułów powiadomień, treści prywatne, cichy kanał, opcjonalne
  przesunięcie planowanego przypomnienia poza godziny ciszy, test lokalny.
- Android: dwa nowe widżety i wybór treści/wierszy. Pulpit aplikacji
  natywnej i PWA: konfigurowalne podglądy widżetów.
- Zachowana zgodność protokołu, bazy i reguł Firestore 0.5.0.
- 10 testów JS, 2 testy Python rejestru i 15 testów Windows v0.10 OK.
  Testów Dart i kompilacji natywnej nie uruchomiono (brak SDK).
  Nie zmierzono zużycia baterii ani nie przetestowano na telefonie.

## 0.5.0 (01.01.2027)

- Rejestr urządzeń z osobnym zaszyfrowanym dokumentem, nazwą, platformą,
  wersją i czasem ostatniej aktywności. Android/iOS i PWA; kod poprawki
  Windows 0.10 w odrębnym folderze. Nie wymaga nowego serwera.
- Odłączenie współpracującego klienta przy następnym sprawdzeniu, bez
  usuwania danych lokalnych; znacznik odłączenia z prewarunkami zapisu.
  Wspólne konto Firebase nie zapewnia indywidualnego odwołania uprawnień.
- Wsparcie standardowych wcześniejszych reguł do czasu rejestracji;
  po rejestracji błąd dostępu zatrzymuje synchronizację. Nowy blok
  reguł wymaga jednorazowej publikacji w projekcie użytkownika.
- AI: 5 oficjalnych dostawców, systemowy widok przeglądarki lub otwarcie
  zewnętrzne, szablony i kopiowanie poleceń bez automatycznych wywołań API.
- Dodano testy Dart i wektor szyfrowania Windows/PWA. 7 testów JS,
  2 testy Python rejestru i 15 testów Windows v0.10 przeszły.
  Nie uruchomiono SDK Flutter, emulatora Firebase ani urządzeń.
  Reguł nie opublikowano, nie zbudowano plików instalacyjnych.

## 0.4.0 (01.01.2027)

- Natywny moduł E-mail dla kont IMAP z bezpośrednim TLS i weryfikacją
  certyfikatu, bez płatnego pośrednika; wiele kont zapisanych lokalnie
  w zabezpieczonym magazynie systemowym po wyrażeniu zgody.
- Foldery, 50 ostatnich wiadomości, szukanie, filtr nieprzeczytanych,
  kolejność dostarczenia, podgląd tekstu MIME (bez zewnętrznych obrazów),
  zaznaczanie grupowe, oznaczanie przeczytania i UID MOVE, gdy serwer
  je obsługuje. Żadne trwałe usuwanie/EXPUNGE nie jest wykonywane.
- Wiadomości pozostają w pamięci na potrzeby bieżącego podglądu; nie są
  dodawane do bazy organizera, jego kopii i synchronizacji. Prywatność
  i blokada ukrywają pocztę. PWA: rozszerzone oficjalne skróty do poczty.
- Brak natywnego OAuth, wysyłania, pobierania załączników i powiadomień
  pocztowych w tle. Dokumentacja POCZTA.md. Flutter 3.41+/Dart 3.11+.
- Dodano testy Dart protokołu i MIME, ale nie uruchomiono ich z braku SDK.
  Nie testowano kont rzeczywistych, nie zbudowano APK ani IPA.

## 0.3.2 (01.01.2027)

- Natywne źródła iOS: bridge Vision/OCR, lokalne przypomnienia, osłona podglądu,
  konfiguracja aparatu i Face ID, instrukcja AltStore Classic.
- Darmowa ścieżka budowania niepodpisanego IPA na macOS przez GitHub Actions,
  skrypt autostartu AltServer na Windows (do ręcznego uruchomienia raz).
- PWA: responsywny organizer, IndexedDB, cache offline, aktualizacje
  service worker, podstawowe moduły, PIN, zdjęcia, kopie i przygotowana
  szyfrowana synchronizacja v1 z Windows, zgodny wektor testowy.
- Nie utworzono repozytorium, nie wdrożono PWA, nie zbudowano ani podpisano IPA.
  Testy kryptograficzne JS przeszły; test przeglądarkowy/iOS do wykonania.
  PWA nie ma natywnych widżetów, OCR, powiadomień w tle ani pełnej edycji
  stałych opłat i oszczędności. Szczegóły w iPHONE_PWA.md.

## 0.3.1 (01.01.2027)

- Centrum aktualizacji Android: ręczne i okresowe sprawdzanie, opis zmian,
  powiadomienie, pominięcie wydania, postęp/anulowanie pobierania APK.
- Jednorazowe ustawienie publicznego repozytorium GitHub Releases; nie wymaga
  płatnego serwera ani logowania na GitHub z telefonu. Repo jeszcze nieutworzone.
- Weryfikacja SHA-256, rozmiaru, tożsamości i wersji pakietu oraz certyfikatów;
  systemowy ekran instalacji, opcjonalna szyfrowana kopia przed aktualizacją.
- Skrypt budowania podpisanego wydania i instrukcja publikacji; testy parsera.
- Wydanie techniczne przed 0.4.0 (moduł poczty nie jest jeszcze ukończony).
- Nie skompilowano APK i nie testowano na telefonie w tym środowisku.

## 0.3.0 (01.01.2027)

- Skaner lokalny: aparat / galeria, obrót, kadr, podgląd i zapis obrazu.
- Dołączony do aplikacji model ML Kit OCR Latin; rozpoznawanie na Androidzie.
- Propozycje danych polskich paragonów: sprzedawca, data i suma brutto.
- Osobne zatwierdzenie wydatku z paragonu, blokada ponownego zapisu z tego skanu,
  zwykły rekord budżetu zgodny z Windows, bez przesyłania zdjęcia i OCR.
- Szukanie dokumentów, edycja metadanych, eksport JPG i kopiowanie OCR.
- Migracja SQLite i kopie zapasowe zawierające lokalne skany; dodatkowe testy.
- Nadal kod źródłowy bez skompilowanego APK. Testy Flutter/Android i OCR
  wymagają środowiska oraz urządzenia.


## 0.2.0 (01.01.2027)

- Tworzenie, edycja, wstrzymywanie i wznawianie stałych opłat na telefonie.
- Naliczanie cykli offline (podczas pracy aplikacji); atomiczna transakcja SQLite,
  identyczne identyfikatory naliczeń jak w Windows 0.10, pomijanie istniejących
  lub trwale usuniętych pozycji, wstrzymanie generatora przy konflikcie.
- Kategorie płatności, zatwierdzanie wpisów budżetu, oczekujące przychody,
  przejście z budżetu do stałych opłat.
- Centrum przypomnień, licznik, rozdzielenie nadchodzących i zaległych,
  wybór odłożenia i przejście do wpisu z powiadomienia po odblokowaniu.
- Sterowanie synchronizacją: przełącznik automatu bez wylogowania, interwał
  15/30/60/120 s, licznik oczekujących zmian, lokalnych rekordów i konfliktów,
  zapamiętanie ostatniej synchronizacji, ponowienia z rosnącą przerwą.
- Testy zgodności generatora z rzeczywistym wzorcem Windows 0.10.
- Nadal wydanie źródłowe, bez APK; kompilacja i testy Flutter/Android wymagają
  przygotowania środowiska. Nie testowano z rzeczywistym Firebase.

## 0.1.0 (31.12.2026)

- Pierwszy projekt Flutter/Dart, pulpit i motywy; moduły organizera,
  SQLite, PIN/biometria, synchronizacja kompatybilna z protokołem Windows,
  aparat, pięć widżetów Android, powiadomienia i zaszyfrowane kopie.
