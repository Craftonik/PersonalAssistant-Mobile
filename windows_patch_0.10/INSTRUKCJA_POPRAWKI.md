# Poprawka rejestru urządzeń dla Personal Assistant Windows 0.10

To poprawka źródłowa; nie jest nowym instalatorem EXE. Nie uruchamiaj jej
na innych wersjach bez dopasowania kodu. W szczególności nie zastępuj
nowszych plików z drugiego czatu.

1. Zamknij aplikację Windows, wyeksportuj kopię danych i skopiuj jej katalog
   źródłowy w bezpieczne miejsce (zachowaj niezmodyfikowaną kopię 0.10).
2. Upewnij się, że plik `sync_ui.py` w katalogu źródłowym pochodzi z 0.10,
   dla której przygotowano tę poprawkę (sprawdzenie PowerShell
   `Get-FileHash .\sync_ui.py -Algorithm SHA256`).
   Oczekiwany skrót jest podany poniżej.
3. Skopiuj **tylko** `sync_ui.py` i `device_registry.py` z tego folderu
   do kopii katalogu źródłowego aplikacji. Nie kopiuj plików SQLite,
   danych logowania ani nie usuwaj istniejących danych użytkownika.
4. Przebuduj EXE skryptem z oryginalnego wydania `Buduj_EXE_Windows.bat`
   i przetestuj nową wersję z kopią danych; jeśli uruchamiasz źródła,
   wykorzystaj oryginalną instrukcję uruchamiania. W Firebase dodaj reguły
   z nowego `firestore.rules` jak opisano w URZADZENIA.md.
5. Ustawienia → Synchronizacja → Moje urządzenia. Urządzenie rejestruje się
   przy następnym cyklu i może zostać nazwane lub odłączone z innego klienta.

Nie uruchomiono GUI Qt ani nie zbudowano EXE w tym środowisku. Przeprowadzono
testy modułu rejestru i testy zgodności oryginalnego silnika 0.10.
W razie problemu przywróć niezmodyfikowaną kopię źródeł/EXE; nie cofaj
samej lokalnej bazy do wcześniejszego stanu bez zachowania aktualnej kopii.

SHA-256 pliku sync_ui.py z bazowej wersji 0.10:
`577419235aaee7a57a7d3ea81be8a62288cbccc6e5fee1052d9c09567b5ebf00`
