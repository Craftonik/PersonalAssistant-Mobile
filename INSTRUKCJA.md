# Personal Assistant Mobile 0.8.0 — wersja źródłowa do testów

02.01.2027 • Android / iOS (źródła), PWA, polski interfejs. Projekt Flutter/Dart, lokalna baza SQLite.
Wydanie **przedpremierowe**. Pakiet zawiera kod źródłowy, zasoby Androida, testy
protokołu i skrypty do utworzenia APK na Twoim komputerze. Nie zawiera
skompilowanego APK. Nie instaluj nic teraz; zachowaj ZIP do czasu, kiedy
będziesz na własnym komputerze.

## iPhone: IPA i PWA
Opcje instalacji bez abonamentu, konfiguracja automatycznego odświeżania AltStore
na Windows oraz GitHub Pages są opisane w iPHONE_PWA.md. Nie ma jeszcze
skompilowanego pliku IPA; przygotowano skrypt i workflow budowania.

## Aktualizacje
Na iPhone konfigurację GitHub Releases i aktualizację przez AltStore opisano
w AKTUALIZACJA_IPA_0.8.0.md. PWA pozostaje bez zmian.

Nowe centrum aktualizacji Android jest w Ustawieniach. Zanim zainstalujesz
pierwszą wydawaną wersję, przeczytaj AKTUALIZACJE.md — jednorazowa konfiguracja
własnego klucza podpisywania i bezpłatnego repozytorium GitHub Releases. Skrypt
Buduj_Wydanie.bat tworzy podpisane wydanie; Buduj_APK.bat nadal tworzy debug.

## 1. Kiedy będziesz na swoim komputerze z Windows

1. Rozpakuj cały ZIP, np. do `C:\PersonalAssistant_Mobile`. Nie uruchamiaj go
   bezpośrednio z archiwum.
2. Zainstaluj stabilny Flutter SDK (3.41 lub nowszy, Dart 3.11+) i dodaj
   jego folder `bin` do zmiennej środowiskowej PATH. Instrukcja:
   https://docs.flutter.dev/get-started/install (wybierz Windows / Android).
3. Zainstaluj Android Studio i Android SDK wraz z narzędziami SDK/Command-line
   Tools. Dokumentacja: https://developer.android.com/studio .
4. Otwórz nowe CMD i wykonaj:
   ```
   flutter doctor
   flutter doctor --android-licenses
   flutter doctor
   ```
   Napraw ewentualne błędy dotyczące Android toolchain. Nie potrzebujesz
   konfiguracji Visual Studio do budowania aplikacji Android.
5. W rozpakowanym folderze kliknij dwukrotnie **Buduj_APK.bat**.
   Skrypt utworzy część projektu Android poleceniem `flutter create`, skopiuje
   nasze natywne zasoby, pobierze zależności, uruchomi analizę i testy, następnie
   zbuduje testowe APK. Pierwsze budowanie wymaga internetu i może potrwać.
   Jeżeli którykolwiek krok zwróci błąd, skrypt nie zgłosi gotowego APK.
6. Po poprawnej budowie plik znajdziesz w:
   `dist\PersonalAssistant_0.8.0_test.apk`.
7. Prześlij ten plik na swój telefon i zainstaluj go. Android może wymagać
   zezwolenia aplikacji otwierającej plik na instalowanie z tego źródła.
   Zezwalaj tylko na instalację przygotowanego przez siebie pliku.
   To kompilacja debug do prywatnych prób, nie publikacja w sklepie.
   Jeśli masz już zbudowaną starszą wersję, przed aktualizacją zrób kopię .pab.
   Użycie tego samego komputera i tego samego klucza debug zwykle pozwala
   zaktualizować aplikację bez kasowania danych; nie odinstalowuj jej
   w razie konfliktu podpisów bez wcześniejszego eksportu danych.

Alternatywnie: kliknij **Przygotuj_projekt.bat**, a potem otwórz folder
w Android Studio (Flutter/Dart). To przygotuje projekt i przeprowadzi
analizę/testy bez budowy APK. Po poprawnej konfiguracji możesz użyć
`flutter run` z emulatorem lub telefonem.

Jeżeli kompilacja nie przejdzie, zachowaj treść błędu i prześlij ją w czacie.
Nie kasuj źródeł ani bazy. Nie ma możliwości potwierdzenia działania aplikacji
bez pierwszej kompilacji i testu na Androidzie.

## 2. Pierwsze uruchomienie

Aplikacja startuje z pustą lokalną bazą, bez wymogu logowania i bez danych
demonstracyjnych. W ustawieniach możesz:

- wybrać motyw jasny, ciemny lub systemowy oraz kolor akcentu;
- włączyć/wyłączyć moduły niezależnie od innych urządzeń;
- wybrać brak blokady, PIN lub biometrię z zapasowym PIN-em (4–12 cyfr);
- wybrać czas automatycznej blokady;
- włączyć powiadomienia i prywatność;
- przypiąć ulubione moduły (dłużej przytrzymaj kafelek) i ulubione wpisy
  (gwiazdka na ekranie szczegółów).

System telefonu zarządza metodą biometrii. Jeśli rozpoznanie się nie uda,
na ekranie odblokowania zawsze można wpisać własny PIN. W razie zapomnienia
PIN-u nie ma zdalnego mechanizmu resetu go bez dostępu do aplikacji; zachowuj
kopie danych i hasła. PIN jest przechowywany jako solony weryfikator PBKDF2,
a nie zwykły tekst. Blokada interfejsu nie szyfruje całej lokalnej bazy SQLite.

## 3. Synchronizacja z istniejącą aplikacją Windows

Wersja Windows 0.10 używa Firebase (nie Supabase). Nie zakładaj drugiego
projektu do telefonu, jeśli już skonfigurowałeś pierwszy komputer.

1. W Windows używaj Personal Assistant 0.10 i instrukcji Firebase
   z tamtego wydania. Utwórz prywatny projekt Firebase na planie Spark,
   standardową bazę Firestore, konto Email/Password i zastosuj reguły
   bezpieczeństwa dołączone w instrukcji Windows. Reguły dla tego protokołu
   są również w pliku `firestore.rules` w tym pakiecie. Nie używaj trybu
   publicznego. Nie włączaj rozliczeń, jeśli zależy Ci na braku opłat.
2. Najpierw wykonaj kopię danych Windows. Skonfiguruj synchronizację w
   programie Windows i sprawdź, czy działa.
3. Na telefonie: Ustawienia → Synchronizacja. Wpisz identyczny Project ID,
   Web API Key, adres e-mail użytkownika Firebase, hasło Firebase
   i **to samo osobne hasło szyfrowania** (minimum 12 znaków).
   Nie zapisuj i nie wysyłaj tych haseł w czacie. Zatwierdź zgodę na
   wysyłanie zaszyfrowanych rekordów. Nie potrzebujesz pliku klucza usługi.
4. Najlepiej najpierw użyć pustej bazy telefonu. Po pierwszej synchronizacji
   sprawdź, czy pojawiły się notatki. Następnie zrób test tworzenia notatki
   w Windows i edycji tej samej notatki na telefonie, potem odwrotnie.
5. Zmiany lokalne są wykrywane po zapisie; zmiany z innych urządzeń
   są sprawdzane domyślnie co ok. 30 sekund, kiedy aplikacja pracuje. W ustawieniach
   wybierz 15, 30, 60 lub 120 sekund albo wyłącz automat (konto zostaje podłączone).
   Możesz kliknąć „Synchronizuj teraz”. Liczniki pokazują oczekujące wpisy, konflikty
   i rekordy lokalne. Po błędzie automatyczne próby są stopniowo opóźniane. W tle system Android może zatrzymywać proces.
   Nie gwarantujemy synchronizacji natychmiastowej przy zamkniętej aplikacji.
6. Jeżeli oba urządzenia zmieniły ten sam rekord, w ustawieniach otwórz
   Konflikty synchronizacji. Porównaj obie wersje i wybierz, którą zachować.
7. Brak internetu nie usuwa danych. Po powrocie połączenia uruchom
   aplikację i pozwól synchronizacji zakończyć się. Wyłączenie/odłączenie
   synchronizacji zachowuje lokalną bazę; ponownie użyj tego samego konta.

Kod zachowuje format rekordów v1 Windows: identyfikatory, znacznik kosza
i trwałego usunięcia, przenośne odwołania, kanoniczny JSON oraz AES-256-GCM,
PBKDF2-HMAC-SHA256 (600 000 iteracji) i ten sam AAD. Klucze są przechowywane
przez systemowy magazyn poświadczeń. Firebase widzi ID i metadane zaszyfrowanych
rekordów. Plan Spark ma limity; po wyczerpaniu limitów działanie lokalne
pozostaje dostępne. Nie testowano jeszcze połączenia telefonu z prawdziwym
projektem Firebase. Bezpieczeństwo całego rozwiązania nie było audytowane.

## 4. Zakres kodu 0.3

- Pulpit, kafelki, globalna wyszukiwarka, ulubione, kosz.
- Kalendarz miesięczny z wydarzeniami, widok dnia, przypomnienia,
  zadania, notatki tekstowe, kontakty, dziennik, grafik pracy.
- Grafik: praca, wolne, urlop, L4; zmiana przez północ, miesięczne godziny.
- Budżet miesięczny, ręczne płatności, oszczędności z historią wpłat i wypłat,
  lista zakupów z opcjonalną ceną, studia, pojazdy, podróże, zakładki WWW.
- Stałe opłaty i subskrypcje: tworzenie reguł codziennych, tygodniowych,
  miesięcznych i rocznych, data końcowa lub bezterminowo, ręczne potwierdzanie
  albo automatyczny zapis w budżecie jako opłacone (bez bankowej weryfikacji).
  Tworzenie kolejnych należności oraz aktualizacja reguły odbywają się
  w jednej transakcji SQLite. Naliczanie działa podczas pracy aplikacji
  także bez internetu, ze zgodnymi z Windows identyfikatorami okresów.
  Wstrzymanie reguły nie usuwa wcześniejszych wpisów; wznowienie pomija
  okres wstrzymania. Konflikt reguły wstrzymuje jej generator.
  Przy wspólnym koncie wiele urządzeń może naliczyć ten sam okres, dlatego
  używamy deterministycznego ID; różniące się wersje mogą nadal wymagać
  rozstrzygnięcia konfliktu. Nie gwarantujemy braku duplikatów przed testami
  z rzeczywistymi urządzeniami.
- Możliwość zrobienia zdjęcia w szczegółach notatki/dziennika; zdjęcie
  jest przechowywane lokalnie na telefonie. Nie jest wysyłane do Firebase.
- Skaner Android: aparat lub galeria, normalizacja orientacji EXIF, obrót
  co 90 stopni, ręczne prostokątne kadrowanie (zakres poziomy i pionowy),
  cofnięcie do oryginału, OCR i zapis JPG oraz edytowalnego tekstu w lokalnej
  bazie dokumentów. Wyszukiwanie po tytule, metadanych i treści OCR, podgląd
  z powiększeniem, eksport JPG lub kopiowanie rozpoznanego tekstu.
- OCR wykorzystuje dołączony do APK model ML Kit Text Recognition v2 dla
  alfabetu łacińskiego. Nie wymaga usług płatnego API ani pobierania modelu
  podczas rozpoznawania. Pobranie zależności podczas pierwszej kompilacji
  wymaga internetu. Dokumentacja API:
  https://developers.google.com/ml-kit/vision/text-recognition/v2/android .
- Paragon: propozycja nazwy sprzedawcy, daty i sumy brutto; niejednoznaczne
  kwoty i daty pozostają puste, a rozpoznane wartości należy sprawdzić.
  Po zapisaniu dokumentu można osobno zatwierdzić wydatek. Zdjęcie i cały
  OCR pozostają lokalne; do Firebase trafia wyłącznie zwykły rekord budżetu
  z zatwierdzoną nazwą, datą, kwotą, kategorią i statusem.
  Czas wpisu ustawiany jest umownie na 12:00, ponieważ paragon może zawierać
  jedynie datę. Jedno zatwierdzenie na skan (identyfikator deterministyczny).
  Ponowne zeskanowanie tego samego paragonu jako oddzielnego dokumentu może
  utworzyć drugi wydatek po ręcznym potwierdzeniu. Usunięcie skanu nie usuwa
  wcześniej zatwierdzonego wydatku. OCR i heurystyki nie są gwarancją
  poprawności odczytu. Nie ma połączenia z bankiem.
- Skaner przechowuje pojedynczy obraz JPG dla dokumentu. Nie obsługuje
  automatycznego wykrywania narożników, korekty perspektywy, skanów
  wielostronicowych PDF ani rozpoznawania pisma odręcznego z gwarancją jakości.
- Android: powiadomienia systemowe, widżety terminów, zadań, grafiku, zakupów
  budżetu, przypomnień i podsumowania dnia; przytrzymaj wolne miejsce na ekranie głównym i dodaj widżet.
  W Android/iOS/PWA: wybierane widżety także na pulpicie aplikacji.
  Ustawienia powiadomień, optymalizacja i diagnostyka: DIAGNOSTYKA.md.
- Powiadomienia są przybliżone: Android może je opóźniać przy oszczędzaniu
  energii, może wymagać zgody i wstrzymać je po wymuszonym zatrzymaniu aplikacji.
  Termin cykliczny jest przesuwany po potwierdzeniu przypomnienia w aplikacji.
  Centrum przypomnień rozdziela zaległe i nadchodzące terminy, pokazuje licznik,
  umożliwia odłożenie o 5, 10, 15, 30, 60 minut lub dobę. Dotknięcie powiadomienia
  otwiera wpis po odblokowaniu aplikacji (lub listę, jeśli wpis jest niedostępny).
- Tryb prywatności ukrywa wybrane kwoty i treści powiadomień oraz w Androidzie
  blokuje przechwytywanie zawartości okna. Włączony PIN/biometria zawsze
  chroni widżety i treści powiadomień; opcja ukrywania widżetu jest domyślnie
  włączona. Kwoty w formularzu edycji nadal można odczytać świadomie.
- Szyfrowane kopie .pab: import, eksport, lokalna automatyczna kopia raz dziennie
  podczas działania aplikacji (3 ostatnie). Kopia zawiera też skany i tekst OCR.
  Limit pojedynczej kopii ok. 25 MB danych, w tym łącznie 16 MB zdjęć i skanów;
  pojedynczy skan maks. 8 MB. Wersja 0.3 wczytuje poprzednie kopie bez skanów;
  kopie 0.3 mają wersję danych 2, więc starsze wydania 0.1/0.2 powinny je
  odrzucać zamiast pomijać nieznane skany. Nie przywracaj ich w starszej aplikacji.
  Migracja lokalnej bazy z wersji 1 do 2 dodaje tabelę skanów bez usuwania
  dotychczasowych danych. Przed aktualizacją zalecany jest eksport kopii. Eksportuj ważne kopie poza aplikację.
  Przywrócenie zastępuje lokalną bazę i odłącza synchronizację, dlatego
  wcześniej wyeksportuj aktualne dane. Nie jest to format kopii Windows.
- E-mail: w aplikacji natywnej dodawanie kont IMAP TLS, foldery, 50 ostatnich
  wiadomości, wyszukiwanie, bezpieczny podgląd tekstowy, oznaczanie i przenoszenie.
  SMTP przez bezpośredni TLS, wysyłanie z DW/UDW, odpowiedzi, przekazywanie
  tekstu, wybór i eksport załączników. Szczegóły: POCZTA.md. PWA oferuje
  oficjalne strony i otwarcie systemowego klienta poczty; OAuth nadal przez oficjalne strony.
  Asystent AI — pięciu dostawców, systemowe okno przeglądarki lub zewnętrzna
  strona, szablony poleceń bez lokalnego zapisu treści.
- Moje urządzenia: osobny szyfrowany rejestr Firebase, nazwy, ostatnia
  aktywność i odłączanie współpracujących klientów. Jednorazowo dopisz
  reguły z nowego firestore.rules; patrz URZADZENIA.md oraz poprawka Windows 0.10.
- Dokumenty lokalne Windows, sejf, poczta, historia rozmów AI, pliki,
  osadzone obrazy, klucze i ustawienia nie są synchronizowane.
- Notatki z Windows wyświetlane jako tekst; świadoma zmiana tekstu usuwa
  powiązane formatowanie HTML. Powiadomienia przy
  zamkniętym procesie zależne od zdalnych zmian wymagają dalszej pracy.
  Rejestr urządzeń pokazuje ostatnią aktywność, nie status online na żywo. Nie ma integracji bankowej.

## 5. Testy

W katalogu `test/` jest test Dart zgodności kanonicznego JSON i AES-GCM
z referencyjnym szyfrogramem wytworzonym przez kod Python Windows 0.10
dla fikcyjnych danych, a także testy konfliktów, grafiku i filtrowania.
Dodano zestaw testów cyklicznych opłat z wzorcem 5 należności i 2 aktualizacji
reguł wygenerowanym przez oryginalny kod Windows; testy obejmują koniec
miesiąca, rok przestępny, istniejące płatności, usunięcia i konflikty.
Nowe testy Dart skanera obejmują sumy PLN, niejednoznaczne odczyty,
separatory kwot, daty i konwersję do zwykłego rekordu budżetu.
Skrypt uruchamia `flutter analyze` i `flutter test` przed budową.

W środowisku przygotowania tej paczki:
- weryfikacja archiwum Windows, kodu protokołu i wzorca szyfrowania;
- wykonano 26 testów oryginalnych modułów synchronizacji i budżetu Windows 0.10 — OK;
- wzorcowe rekordy naliczania opłat przeszły walidację protokołu Windows;
- kontrola struktury nawiasów i stringów źródeł Dart oraz składni XML Android;
- **nie uruchomiono Flutter SDK, analizatora Dart, kompilacji Kotlin/Gradle
  ani testów telefonu** (brak środowiska Flutter/Android).

Proponowany test na telefonie: utwórz zadanie offline → uruchom ponownie →
sprawdź dane; przetestuj wybór modułów; ustaw PIN, zablokuj aplikację, użyj
biometrii i zapasowego PIN; ustaw przypomnienie; dodaj widżety; zapisz i
przywróć kopię danych testowych; dodaj zdjęcie; następnie sprawdź synchronizację
z prywatnym testowym projektem Firebase, w tym konflikt i kosz.

## 6. Jak przetestować skaner

1. Otwórz moduł Skaner lub Budżet → Skanuj paragon. Zrób zdjęcie testowego
   paragonu albo wybierz istniejący obraz z galerii. Nie używaj przy pierwszych
   testach dokumentów zawierających poufne dane.
2. Obróć obraz, wybierz zakres kadrowania i zastosuj kadr. Sprawdź podgląd,
   przetestuj przywrócenie oryginału. Natomiast po zmianie kadru ponów OCR.
3. Wyłącz internet i wybierz Rozpoznaj tekst (OCR). Sprawdź datę i sumę;
   jeśli odczyt jest niepełny, wpisz je ręcznie. Zapisz lokalnie.
4. Otwórz zapisany paragon, sprawdź edycję i powiększenie obrazu, następnie
   zatwierdź wydatek. Upewnij się, że nie można zatwierdzić go powtórnie.
5. Przy włączonej synchronizacji sprawdź, czy Windows widzi pozycję budżetu,
   a nie obraz ani tekst OCR. Przeprowadź test kopii .pab i odtworzenia na
   pustej bazie z fikcyjnymi informacjami.
