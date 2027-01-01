# Personal Assistant Mobile 0.6.0 — wydajność i diagnostyka

## Synchronizacja
Dotychczasowe dane, szyfrowanie i protokół pozostają bez zmian. Nie trzeba
tworzyć nowego projektu ani płatnego serwera. Reguły Firestore z 0.5.0
pozostają właściwe; jeśli nie zostały jeszcze dodane, patrz URZADZENIA.md.

Ustawienia → Synchronizacja:
- Automatycznie, interwał 15 s, 30 s (domyślny), 1 min, 2 min, 5 min lub
  15 min. Krótszy interwał oznacza więcej odczytów i ruchu w sieci.
- Wysyłaj zaraz po zapisie (domyślnie włączone). Opcjonalnie wyłącz, aby
  zgrupować zmiany w następnym cyklu. Zapis zawsze jest lokalny.
- Wyłącz automat, jeśli chcesz pracować wyłącznie lokalnie do czasu
  ręcznego naciśnięcia Synchronizuj. Ustawienie dotyczy organizera, nie
  blokuje sieci modułów poczty, AI ani sprawdzania aktualizacji.
- Timer automatu i opóźnione wysyłanie zatrzymują się, gdy aplikacja nie
  jest na pierwszym planie (w PWA także przy zablokowanym ekranie PIN).
  Cykl rozpoczęty wcześniej może się zakończyć. Po powrocie wznowienie
  szanuje interwał oraz opóźnienie po błędach. Nie obiecujemy natychmiastowej
  synchronizacji, kiedy iOS/Android zamroził aplikację.
- Android/iOS: synchronizacja odświeża lokalne wpisy po rzeczywistym
  pobraniu zmian. Przeliczanie planów płatności ma osobny cykl
  lokalny (co ok. minutę podczas pracy, jeśli plan wymaga przeliczenia),
  a kopia automatyczna po utworzeniu dziennego pliku nie jest sprawdzana
  co kilka sekund. Błędy kopii ponawiane są po ok. 10 minutach.
- PWA: wysyłanie po zapisach jest opóźnione o 1,5 sekundy, kolejne zmiany
  są grupowane. Bez zmian nie odświeżamy całej zawartości interfejsu po
  każdym cyklu. PWA nie nalicza samodzielnie stałych opłat.

To optymalizacja kodu, nie zmierzony procent oszczędności baterii.
Nie ma konieczności wyłączania systemowej optymalizacji baterii ani
nadawania specjalnych uprawnień do dokładnych alarmów.

## Powiadomienia i prywatność
- W natywnej aplikacji włącz powiadomienia, potwierdź zgodę systemu.
- Wybierz moduły (domyślnie wszystkie obsługiwane) i ustaw opcjonalnie
  powiadomienia bez dźwięku oraz bez tytułu wpisu. PIN / biometria i tryb
  prywatności nadal wymuszają treść ogólną.
- Godziny ciszy są domyślnie wyłączone. Proponowany przedział po włączeniu:
  22:00–06:00, można go zmienić. Dotyczy planowanego czasu dostawy
  lokalnego przypomnienia. Jeśli jego planowany czas wypada w ciszy,
  powiadomienie jest przekazywane w zaplanowaniu na koniec przedziału,
  ale samo zadanie pozostaje z pierwotnym terminem. Jednakowe godziny
  oznaczają brak przesunięcia. System może opóźnić dostawę, również po
  restarcie i przy oszczędzaniu energii; to nie globalny tryb "Nie przeszkadzać".
- Cichy Android ma oddzielny kanał powiadomień. Ustawienia kanału lub
  systemowy tryb skupienia mogą mieć pierwszeństwo.
- Z listy przypomnień nadal można obsłużyć zadanie przed dostawą
  przesuniętego powiadomienia. Zmiana filtrów nie usuwa wpisów.
- Przycisk Test przekazuje jedno neutralne lokalne powiadomienie do
  systemu, niezależnie od przedziału ciszy. Sprawdź, czy faktycznie
  pojawiło się na telefonie. Nie jest ono dodawane do organizera.
- Alarmy lokalne zaplanowane przed opuszczeniem aplikacji pozostają
  w systemie. iOS planuje do 60 najbliższych, Android używa alarmów
  przybliżonych. Kolejne/zmienione przez PC przypomnienia pojawią się
  po następnym synchronizowaniu telefonu.
- PWA bez dodatkowego serwera nie ma powiadomień systemowych ani
  ustawień ciszy systemowych; przypomnienia są widoczne w aplikacji.

## Widżety
Nowe widżety Android: Przypomnienia i Mój dzień, obok zadań, kalendarza,
grafiku, zakupów i budżetu. Wybierz widżety na ekranie systemowym przez
przytrzymanie wolnego miejsca i menu widżetów. Możesz określić 2 lub 4
wiersze i wyłączyć treść wybranego widżetu. Fizyczne usunięcie kafelka
z ekranu systemowego odbywa się w launcherze.

W natywnej aplikacji i w PWA: Ustawienia → Widżety → Pokaż na pulpicie.
Domyślnie wyłączone, aby nie zmieniać dotychczasowego układu.
Domyślnie treść jest ukryta (także w podglądzie). PIN, biometria i tryb
prywatności wymuszają ukrycie treści. Na iPhonie wersja bez płatnego
konta deweloperskiego nadal nie zawiera rozszerzenia WidgetKit, a
wersja PWA nie tworzy widżetów systemowych.

## Diagnostyka
Ekran Ustawienia → Diagnostyka pokazuje konfigurację synchronizacji,
ostatni pomyślny cykl, wynik i czas ostatniej próby, kolejkę, konflikty,
liczbę wpisów/załączników oraz w natywnych klientach uprawnienia
powiadomień, stan oszczędzania energii i liczbę oczekujących przypomnień
(Android: szacunkową, iOS: odczyt listy systemowej). Android pokazuje
sygnał walidacji sieci przez system, PWA sygnał przeglądarki; nie są to
testy dostępu do danego serwera.

Przycisk Sprawdź spójność bazy wykonuje SQLite PRAGMA quick_check(1)
(tylko odczyt). W PWA Sprawdź strukturę danych weryfikuje schemat
lokalnych rekordów, nie naprawia IndexedDB. Nie usuwa żadnych danych.
Raport można skopiować ręcznie; zawiera liczniki, stan i czas, bez
adresów e-mail, identyfikatorów urządzeń, kluczy, ścieżek i treści wpisów.
W trybie prywatności kopiowanie raportu jest wyłączone, a liczniki ukryte.
Raport nie jest wysyłany samoczynnie i nie zapisujemy historii diagnostyki.

## Status testów
- 10 testów JavaScript przeszło (w tym 3 nowe: interwał, tryb ręczny,
  ponowienie/backoff, grupowanie zmian i filtr widżetów).
- 2 testy Python rejestru urządzeń i 15 testów Windows 0.10 przeszło,
  lokalny test SQLite quick_check również.
- Dodano testy Dart interwałów, ciszy, selekcji widżetów i warunków
  naliczania płatności. Bez SDK Flutter/Dart nie uruchomiono ich.
- Nie wykonano kompilacji Kotlin/Gradle ani Swift/Xcode, testów sprzętowych
  alarmów, widżetów, baterii i rzeczywistego Firebase. Nie zbudowano APK,
  IPA lub EXE. Test przeglądarkowy PWA nie jest dostępny z powodu braku
  działającego Chromium w środowisku; testy JS wykonano niezależnie.
- Przed użyciem na ważnych danych testuj na kopii: synchronizację w tle
  i po powrocie, edycje z dwóch urządzeń, ciche przypomnienie i przedział
  przechodzący przez północ, zmianę ustawienia ciszy po dostawie,
  odrzucenie zgody systemowej, retry po utracie internetu, lokalne
  naliczanie opłat podczas ręcznego trybu, prywatność wszystkich widżetów
  oraz kopię dzienną po restarcie i zmianę dnia.
