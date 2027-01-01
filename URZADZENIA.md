# Personal Assistant 0.5.0 — urządzenia i AI

## Jednorazowe przygotowanie Firebase
Zachowujemy dotychczasowe konto, projekt i hasło szyfrowania. Nie trzeba
zakładać nowego serwera ani wprowadzać kluczy do kodu.

1. Zapisz kopię lokalnych danych na każdym urządzeniu.
2. W Firebase Console otwórz **Firestore Database → Rules** w swoim projekcie.
   Zachowaj kopię obecnych reguł przed zmianą.
3. Jeżeli używasz standardowych dołączonych wcześniej reguł organizera,
   zastąp je zawartością `firestore.rules` z tej paczki i opublikuj. Jeśli
   samodzielnie dodawałeś inne kolekcje/reguły, dopisz tylko nowy blok
   `match /users/{uid}/devices/{deviceId}` we właściwym miejscu.
4. Przejdź do Ustawienia → Synchronizacja → Moje urządzenia. Po pierwszym
   połączeniu urządzenie pojawi się na liście; możesz nadać mu własną nazwę.
   Komputer z wersją 0.10 wymaga poprawki opisanej niżej. Wersja PWA musi
   odświeżyć service workera i ponownie połączyć się z Firebase.
5. Nadal korzystaj z projektu Spark, jeśli zależy Ci na braku opłat.
   Nowy rejestr dokłada odczyt własnego małego dokumentu przy cyklu
   synchronizacji i zapis aktywności maksymalnie raz na 5 minut (oprócz zmian
   nazwy i rejestracji). Lista odczytywana jest na żądanie.
   Przy trzech urządzeniach działających 24 h i cyklu co 30 s oznacza to
   około 8640 dodatkowych odczytów i 864 zapisów na dobę, bez listowania
   i innych transakcji. Łączne użycie wszystkich klientów musi mieścić się
   w darmowych limitach. Monitoruj Usage w Firebase Console.
   Dokumentacja limitów: https://firebase.google.com/docs/firestore/quotas

Bez nowych reguł dotychczasowa synchronizacja niezarejestrowanych urządzeń
pozostaje dostępna; lista poinformuje o konieczności aktualizacji. Po
zarejestrowaniu klient nie pomija błędów dostępu do swojego dokumentu;
przy braku połączenia dane organizera pozostają lokalne.

## Moje urządzenia
- Nazwa, platforma, wersja modułu, orientacyjny czas ostatniej aktywności.
- Metadane szyfrowane AES-GCM tym samym wspólnym kluczem, ale z odrębnym
  kontekstem `device-v1:<identyfikator>`; dane nie trafiają do kolekcji
  `records`. Flaga odłączenia jest jawna w prywatnej kolekcji użytkownika.
- Urządzenia nie korzystają z identyfikatorów sprzętowych ani nazw hosta;
  losowy identyfikator instalacji/sesji jest przechowywany lokalnie.
- Z listy można odłączyć inne urządzenie. Współpracujący klient sprawdza flagę
  przed następnym cyklem synchronizacji, usuwa lokalną sesję i zachowuje
  organizer offline. Cykl już rozpoczęty może się jeszcze zakończyć.
  Ponowne połączenie wymaga świadomego logowania i nowego identyfikatora.
  Flagi odłączenia nie można cofnąć przez zwykły zapis heartbeat.
- Lista nie mierzy statusu online; klient odczytuje czas ostatniego heartbeat,
  zależny od zegara urządzenia, aktywności, sieci, limitów i systemu.
- Wylogowanie lokalne bez internetu lub reinstalacja mogą pozostawić na
  liście nieaktywną pozycję; odłącz ją z innego urządzenia.
- PWA przechowuje identyfikator w IndexedDB, ale tokeny i hasło wyłącznie w
  pamięci. Przy zamknięciu i ponownym otwarciu wymaga ponownego zalogowania.
- W trybie prywatności lista i panel AI są ukrywane. Rejestr jest metadanymi
  technicznymi samego połączenia, nie zawiera treści wiadomości ani wpisów.

**Granica bezpieczeństwa:** wszystkie urządzenia mają wspólnego użytkownika
Firebase. Rejestr jest mechanizmem współpracy klientów, nie osobnym systemem
uprawnień. Stare/zmodyfikowane aplikacje mogą nadal użyć wspólnych poświadczeń.
Nie usuwa zdalnie żadnych danych z telefonu. W przypadku utraty urządzenia
należy przede wszystkim zabezpieczyć wspólne konto, zresetować hasło i
unieważnić sesje przez odpowiednie mechanizmy administracyjne Firebase.
Nie zmieniaj pochopnie klucza szyfrowania — rekordy nadal są zaszyfrowane
dotychczasowym kluczem.

## Poprawka Windows 0.10
Folder `windows_patch_0.10` zawiera zmiany do **źródeł dokładnie wersji 0.10**.
Nie zmienia istniejącej bazy ani formatu jej rekordów. Zastąpienie pliku
w folderze z samym EXE nie wystarczy: wymagane jest ponowne zbudowanie
programu Windows ze źródeł. Szczegóły w instrukcji w folderze poprawki.

## Asystent AI
Wybierz ChatGPT, Gemini, Claude, Copilot lub Perplexity. W natywnej aplikacji
preferowane jest systemowe okno przeglądarki (iOS Safari View / Android Custom
Tabs, jeśli dostępne), z alternatywą otwarcia w zewnętrznej przeglądarce lub
aplikacji dostawcy. Nie przechwytujemy żadnych formularzy logowania ani nie
wykonujemy zapytań do nieoficjalnego API. Historia pozostaje u dostawcy,
który może zapamiętywać ją zgodnie ze swoimi ustawieniami; tryb systemowego
okna nie wymusza anonimowej sesji przeglądarki.

Polecenia przygotowywane są tylko w pamięci. Możesz skorzystać z szablonu,
zmienić tekst, skopiować go i samodzielnie wkleić po otwarciu dostawcy.
Organizator nie przekazuje automatycznie danych z kalendarza, finansów,
notatek ani poczty. Schowek systemowy może sam przechowywać skopiowany tekst.
W PWA dostawca otwiera się w nowej karcie. Aplikacja nie używa płatnego API;
korzystasz z własnego dostępnego planu dostawcy.

## Testy i ograniczenia
- Wykonano 7 testów JS (w tym 3 nowe: format, zgodność szyfrowania z Windows,
  rejestracja, ograniczenie heartbeat, nazwa i odłączenie) i 2 testy Python
  nowej poprawki na symulowanej bazie; 15 obecnych testów Windows v0.10 OK.
- Nowe testy Dart dodano, lecz nie uruchomiono bez Flutter/Dart.
- Próba przeglądarkowego smoke testu PWA nie uruchomiła Chromium (brak binarnego
  pliku przeglądarki w środowisku). Testy JS protokołu wykonano osobno.
- Nie wykonano testów Firebase Emulator ani rzeczywistego projektu,
  nie wdrożono reguł, nie zbudowano APK, IPA ani EXE i nie sprawdzono
  logowania do stron AI na telefonie.
- Przed użyciem na ważnych danych testuj na oddzielnym koncie/projekcie:
  zachowanie 0.10 przy nowych regułach, rejestrację każdego z trzech
  klientów, nazwę i ponowny odczyt, odłączenie przy pracy offline i
  następnym cyklu, błąd sieci/uprawnień, równoczesne odłączenie i heartbeat,
  zachowanie wpisów i ponowne ręczne logowanie.
