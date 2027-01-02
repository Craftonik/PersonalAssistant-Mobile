# Personal Assistant Mobile — aktualizacja natywna 0.8.0 (build 10)

To paczka kodu źródłowego do aktualizacji istniejącego repozytorium
Craftonik/PersonalAssistant-Mobile. Nie zawiera skompilowanego instalatora.
PWA 0.7.0, jej workflow, Firebase, dane i protokół synchronizacji nie są zmieniane.

## 1. Wgraj poprawkę na GitHub

1. Rozpakuj ZIP. Zrób kopię danych w aktualnej aplikacji na iPhone (Ustawienia
   → Kopie zapasowe → eksport; zachowaj plik i hasło poza aplikacją).
2. Otwórz https://github.com/Craftonik/PersonalAssistant-Mobile na gałęzi main.
3. Jeżeli używasz przeglądarki: Code → Add file → Upload files.
   Przeciągnij katalogi lib i test oraz pubspec.yaml, CHANGELOG.md, ROADMAP.md,
   INSTRUKCJA.md, AKTUALIZACJA_IPA_0.8.0.md. Nie przeciągaj katalogu nadrzędnego
   ani pliku ZIP. Sprawdź podgląd ścieżek (np. lib/calendar_screen.dart,
   test/organizer_query_test.dart). Zatwierdź Commit changes na main.
   Alternatywnie skopiuj te pliki do lokalnego repozytorium i zatwierdź zmianę Git.
4. Zaktualizuj istniejący plik workflow osobno:
   https://github.com/Craftonik/PersonalAssistant-Mobile/blob/main/.github/workflows/build-ios.yml
   Kliknij ołówek Edit, zastąp całą zawartość treścią
   .github/workflows/build-ios.yml z paczki, Commit changes.
   Nie edytuj publish-pwa.yml i nie uruchamiaj publikowania PWA.
5. Pliki w ZIP są aktualizacją, NIE pełną zawartością repozytorium.
   Pozostaw wszystkie pliki, których nie ma w paczce. Nie kasuj katalogów lib/test.

## 2. Zbuduj IPA

1. Wejdź w Actions → Build iPhone IPA → Run workflow (gałąź main).
2. Opcjonalnie zaznacz prepare_release (przygotowanie szkicu wydania).
   Jeśli nie zaznaczysz, standardowy artefakt IPA nadal zostanie zbudowany.
3. Poczekaj na zielony wynik analizy, testów i kompilacji.
4. W Artifacts pobierz PersonalAssistant-iOS-unsigned, rozpakuj ZIP.
   Otrzymasz PersonalAssistant.ipa do podpisania w AltStore Classic.
5. Jeżeli zaznaczyłeś prepare_release, po kompilacji powstanie szkic wydania
   GitHub Releases: v0.8.0+10. Wejdź w Releases, sprawdź nazwę załącznika
   PersonalAssistant.ipa i treść wydania, dodaj opis zmian i kliknij
   Publish release (nie ustawiaj jako pre-release). Wydanie nie jest publikowane
   automatycznie. Jeśli tag już istnieje, workflow nie nadpisuje wydania.
   Publikuj tylko binarny pakiet aplikacji i publiczny opis — nigdy kopii danych,
   haseł, kluczy ani konfiguracji prywatnej.

## 3. Zainstaluj na iPhone bez odinstalowania poprzedniej wersji

- W AltStore Classic użyj My Apps → +, wybierz nowy PersonalAssistant.ipa.
- Użyj tego samego Apple ID i działającego AltServera na Windows.
- Nie odinstalowuj starej wersji: przy zgodnym identyfikatorze i podpisie ma to
  zachować lokalną bazę. Jeśli AltStore zgłasza konflikt, nie usuwaj aplikacji,
  tylko sprawdź kopię i przyczynę.
- Po otwarciu przejdź w Ustawienia → Aktualizacje. Wersja powinna być 0.8.0,
  kompilacja 10.

## 4. Kolejne aktualizacje w aplikacji

Ustawienia → Aktualizacje → Użyj repozytorium projektu
(lub wpisz Craftonik/PersonalAssistant-Mobile i zapisz).
Do sprawdzania wymagane jest publiczne stabilne wydanie z plikiem
PersonalAssistant.ipa, poprawnym rozmiarem, metadanymi SHA-256 i tagiem
vMAJOR.MINOR.PATCH+BUILD (rosnący BUILD). Aplikacja sprawdza aktualizację raz
na dobę przy uruchomieniu, odblokowaniu lub wznowieniu; można wybrać
Sprawdź teraz. Na pulpicie pojawi się informacja o nowej wersji.
Pobierz IPA w Safari → wybierz plik w AltStore. Aplikacja waliduje metadane
wydania i adres GitHub, lecz nie plik po pobraniu przez Safari.
AltStore odnawia podpis niezależnie. Bez konta płatnego instalacja nowej wersji
wymaga podpisania przez AltStore; nie obiecujemy samoczynnego instalowania IPA.

## 5. Krótki test po instalacji

- Kalendarz: przełącz Dzień/Tydzień/Miesiąc, wybierz inną datę i wróć na Dzisiaj.
- Sprawdź wpis przechodzący przez północ i zmianę nocną w grafiku.
- Wyszukaj „lodz” dla wpisu „Łódź”, użyj filtrów i sortowania.
- Dodaj testową notatkę na telefonie, zaktualizuj ją na Windows i odwrotnie.
- Wyłącz Wi-Fi/dane, sprawdź kalendarz i wyszukiwanie, włącz internet i zsynchronizuj.
- W ustawieniach aktualizacji wybierz repozytorium, sprawdź wersję (po
  opublikowaniu wydania 0.8.0 aplikacja powinna zgłosić aktualną wersję).
- Jeżeli kompilacja lub instalacja nie przejdzie, zachowaj komunikat błędu
  i nie usuwaj działającej wersji.

Weryfikacja lokalna: 10 testów JS oraz 2 testy rejestru urządzeń i 15 testów
Windows v0.10 przeszły; 24 pliki PWA / protokołu / synchronizacji / bazy
porównano bajt w bajt z 0.7.0 — wszystkie identyczne. Sprawdzono składnię YAML.
Flutter, Xcode oraz iPhone nie są dostępne w środowisku roboczym: testy Dart,
pełna kompilacja i testy na urządzeniu są do przeprowadzenia w GitHub Actions
i na Twoim iPhone. W paczce znajdują się dodatkowe testy kalendarza, wyszukiwarki
i walidacji wydania IPA.
