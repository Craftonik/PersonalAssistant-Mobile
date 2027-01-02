# Kierunek dalszych prac

Ustalona zasada projektu: rozwój kolejnych zatwierdzonych modułów bez pytania
użytkownika o zgodę na rozpoczęcie etapu. Pytania tylko w razie rzeczywistej
konieczności, np. wyboru danych logowania lub ryzyka modyfikacji danych.
Zatwierdzanie wydatków w samej aplikacji pozostaje świadomą czynnością użytkownika.

- 0.1: podstawowe moduły, wygląd, SQLite, PIN/biometria, offline, synchronizacja,
  prywatność, zdjęcia, widgety, kopie.
- 0.2: cykliczne opłaty, ulepszone przypomnienia i sterowanie synchronizacją.
- 0.3: skaner i OCR na urządzeniu, lokalne dokumenty, zatwierdzane wydatki.
- 0.3.1: centrum aktualizacji Android, podpisane wydania przez GitHub Releases.
- 0.3.2: źródła iOS, darmowa ścieżka do IPA z AltStore, PWA bez odnawiania.
- 0.4: poczta IMAP TLS (Android/iOS), podgląd, foldery i działania grupowe;
  konta OAuth i wysyłanie do dalszego wdrożenia.
- 0.5: moduł AI przez oficjalne strony i szablony, rejestr własnych urządzeń,
  aktywność, odłączanie oraz poprawka źródeł Windows 0.10.
- 0.6: diagnostyka, optymalizacja cykli, ustawienia powiadomień, godziny ciszy,
  dodatkowe widżety Android i podglądy w aplikacji.
- 0.7: poczta wychodząca przez TLS, DW/UDW, odpowiedzi, przekazywanie tekstu,
  załączniki i ustawienia dostawcy; PWA z systemowym klientem poczty.
- 0.8: natywny kalendarz dzień/tydzień/miesiąc, wyszukiwanie i filtrowanie,
  sprawdzanie wydań IPA. PWA pozostaje w wersji 0.7.
- Następne: testy na iPhone, dalsze usprawnienia organizera i dostępności.
  OAuth wymaga konfiguracji klientów u dostawców; obecnie oficjalne strony.
- Przed wydaniem instalatora: kompilacja Flutter/Gradle na Androidzie,
  uruchomienie testów Dart, test telefonu i testy na wspólnym Firebase.
  Połączenie z prawdziwymi kontami sprawdzać dopiero po konfiguracji użytkownika
  i bez przesyłania haseł w czacie. Testy synchronizacji zaczynać od kopii danych.
