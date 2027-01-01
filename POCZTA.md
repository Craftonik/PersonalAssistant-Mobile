# Poczta w Personal Assistant Mobile 0.7.0

## Android i iPhone (Flutter)

1. W ustawieniach włącz moduł E-mail, następnie otwórz go z pulpitu.
2. Dodaj konto. Wpisz swój adres/login, serwer IMAP TLS, port (najczęściej 993)
   i hasło aplikacji zgodnie z wymaganiami dostawcy. Nie przesyłaj tych danych
   w czacie. Po świadomej zgodzie aplikacja próbuje połączenia i dopiero
   po zalogowaniu zapisuje dane konta w systemowym Keychain/Keystore.
   Każde konto należy dodać osobno na każdym urządzeniu.
3. Wybierz folder, odśwież listę i otwórz wiadomość. Dostępnych jest do 50
   ostatnich pozycji według kolejności dostarczenia (UID); wyszukiwanie dotyczy
   tylko pobranych nagłówków. Podgląd nie oznacza samoczynnie wiadomości
   jako przeczytanej. Treść do 5 MB jest pobierana na żądanie.
4. Zaznacz wiadomości, aby zmienić status, przenieść je do folderu lub kosza
   oznaczonego przez serwer. Przenoszenie jest dostępne tylko przy obsłudze
   UID MOVE. Aplikacja nie wysyła EXPUNGE i nie oferuje trwałego usuwania.
   Zmiana flag/przeniesienie jest widoczne u dostawcy i na innych urządzeniach.
   W razie błędu odśwież listę przed ponowieniem czynności.
5. Możesz edytować lub odłączyć konto; odłączenie usuwa dane logowania
   z magazynu tej aplikacji, nie usuwa skrzynki ani wiadomości u dostawcy.

## Wysyłanie i załączniki (Android/iOS)
- W menu konta wybierz Edytuj konto. Opcjonalnie wpisz oficjalny serwer SMTP
  z **bezpośrednim TLS** (zwykle 465). Wysyłanie korzysta z tego samego
  adresu i hasła aplikacji co IMAP. Nie ma połączeń typu STARTTLS/587
  ani cofania do połączenia nieszyfrowanego; nie wpisuj serwera wymagającego STARTTLS.
  Po zgodzie aplikacja próbuje zalogować się do IMAP i SMTP. Starsze zapisane
  konta nie dostają automatycznie serwera wychodzącego.
- Przycisk Nowa wiadomość: odbiorcy, DW i UDW, temat, treść, do 10 załączników
  o łącznym rozmiarze 8 MiB. Adresy ASCII oddzielaj przecinkami lub średnikami,
  maksymalnie 30 unikalnych odbiorców. Treść tekstowa UTF-8 i kodowanie MIME
  wspierają polskie znaki; temat maks. 500 znaków. Nazwy plików są
  upraszczane do bezpiecznych znaków ASCII. UDW nie pojawia się w nagłówkach.
- Wymagane jest potwierdzenie odbiorców i załączników przed każdą wysyłką.
  Komunikat o przyjęciu przez SMTP nie oznacza potwierdzenia dostarczenia
  do finalnej skrzynki. Zapis kopii w Wysłanych zależy od dostawcy; aplikacja
  nie wykonuje dodatkowego IMAP APPEND, by nie tworzyć kopii podwójnie.
- W podglądzie wiadomości możesz wybrać Odpowiedz (Reply-To lub From)
  albo Przekaż. Odpowiedź zawiera cytat; przekazanie to tekst, nie oryginał
  MIME. Każdy szkic jest edytowalny. Załączniki oryginału nie są przekazywane
  automatycznie — zapisz wybrany plik i ręcznie dodaj go do nowej wiadomości.
- Przy otwarciu wiadomości pobierana jest całość do 5 MiB do pamięci.
  Rozpoznane załączniki MIME (maks. 30) można zapisać osobno przez systemowy
  wybór miejsca; nie są samoczynnie otwierane ani zapisywane. Niepoprawne
  części MIME mogą zostać pominięte. Nieznanych plików nie otwieraj.
- Jeśli po DATA brak potwierdzenia, stan jest niepewny. Nie ma automatycznego
  ponawiania — sprawdź pocztę dostawcy. Blokada/tryb prywatności unieważnia
  podgląd i szkic, przerywa aktywną sesję SMTP, ale nie może cofnąć wiadomości
  już przekazanej serwerowi. Rozpoczętego systemowego eksportu pliku także
  nie można niezawodnie cofnąć po wyświetleniu wyboru miejsca.
- Szkice są tylko w pamięci, bez zapisu po zamknięciu edytora. Nie ma
  kolejki offline, kontaktów serwerowych, OAuth, automatycznego zapisu
  historii, odpowiedzi wszystkim ani HTML w edytorze.

## Dostawcy i wymagania
- Gmail: imap.gmail.com, port 993; smtp.gmail.com, port 465 (przycisk ustawień Gmail). Potrzebne hasło aplikacji, o ile konto je
  dopuszcza (wymaga weryfikacji dwuetapowej). Nie każde konto/organizacja
  pozwala na hasła aplikacji. Instrukcja: https://support.google.com/accounts/answer/185833?hl=pl
- Microsoft Outlook/365: użyj oficjalnej strony. Natywny OAuth2 nie został
  jeszcze wdrożony; zwykłe hasło nie zastępuje wymaganego nowoczesnego logowania.
- Inni dostawcy: sprawdź ich własne ustawienia IMAP TLS i zgodność z hasłami
  aplikacji / uwierzytelnianiem LOGIN. Konto i serwer muszą obsługiwać ASCII
  dla loginu i hasła; kodowane nazwy folderów IMAP (modified UTF-7) są obsługiwane.
- Nie trzeba uruchamiać dodatkowego serwera ani kupować subskrypcji aplikacji.
  Sama usługa pocztowa podlega warunkom danego dostawcy.
- PWA (instalacja bez odnawiania na iPhonie) nie może nawiązać surowego
  połączenia TCP/IMAP. Oferuje oficjalne strony Gmail, Outlook, WP, Onet i Interia,
  bez przekazywania lub zapamiętywania haseł. Przycisk Nowa wiadomość
  otwiera domyślnego klienta systemowego (mailto:), jeśli został skonfigurowany;
  wysyłanie i załączniki obsługuje ten klient, nie PWA.

## Prywatność i ograniczenia
- Logowanie tylko przez połączenie TLS z domyślną weryfikacją certyfikatu.
  Brak opcji wyłączającej weryfikację lub cofającej do niezabezpieczonego IMAP.
  Wpisuj wyłącznie oficjalny, zweryfikowany adres serwera dostawcy.
- Treść odczytywana jako tekst (HTML konwertowany na tekst, nie uruchamiany).
  Brak automatycznego pobierania obrazów zewnętrznych i skryptów. Załączniki
  z otwartej wiadomości dekodowane są w pamięci, bez automatycznego eksportu.
- Dane konta są w systemowym zabezpieczonym magazynie, poza SQLite organizera.
  Nagłówki i treści są pobierane do pamięci; nie są zapisywane do lokalnego
  cache, kopii .pab ani synchronizacji Firebase. Poczta wymaga internetu.
  Organizer, zapisane notatki, zadania, kalendarz i budżet działają offline.
- Podgląd ukrywa się w trybie prywatności i po blokadzie aplikacji.
  Nie ma automatycznego odpytywania poczty w tle ani OAuth. Funkcje poczty
  wymagają testów na urządzeniu i koncie dostawcy.

## Testy
Dart: test/mail_imap_test.dart (fragmentacja odpowiedzi i literałów, przekroczenie
limitów, kodowanie folderów, walidacja danych, MIME/HTML i UID).
Po pierwszej kompilacji: konto testowe, zawartość pustego folderu, duże wiadomości,
odłączony internet, nieprawidłowy certyfikat, blokada aplikacji, wielokontowość,
odznaczenie przed operacją, przeniesienie pojedynczej i wielu wiadomości,
zmiana UIDVALIDITY pomiędzy odczytem i zapisem, serwer pozbawiony UID MOVE.
Testuj na specjalnym koncie bez istotnych wiadomości; nie uruchamiano Flutter
ani połączenia z rzeczywistymi skrzynkami w środowisku przygotowania.

Dart: test/mail_smtp_test.dart (migracja konta, walidacja adresów/tematu,
kodowanie MIME, UDW, załączniki, dot-stuffing i fragmentacja odpowiedzi).
Próby późniejszej kompilacji: wysłanie na własny adres, odrzucony odbiorca,
SMTP bez AUTH, błędny certyfikat, awaria przed/po DATA, blokada lub otwarcie
wyboru pliku, polskie znaki, UDW, MIME, przyjęcie do Wysłanych przez dostawcę.
Nie uruchamiano SDK Flutter ani prawdziwego SMTP. Nie wysłano żadnej wiadomości.

Dokumentacja dostawców:
- https://support.google.com/mail/answer/7126229?hl=pl
- https://support.google.com/accounts/answer/185833?hl=pl
- https://support.microsoft.com/pl-pl/outlook/pop-imap-and-smtp-settings-for-outlook-com
