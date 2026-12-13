# Plan etapów TANKI

Każdy etap startuje dopiero po wyraźnej zgodzie właściciela. Agent nie zaczyna następnego etapu „przy okazji”.

Etap 0 i etap 1 są na `main`, bo GitHub Pages i prerelease `latest` publikują się tylko z tej gałęzi, a właściciel odbiera grę tymi buildami. To odstępstwo od reguły „dalsze etapy idą pull requestem”. Etap 2 czeka na osobną zgodę.

Kryteria poniżej są warunkiem odbioru. Co nie jest na liście, nie wchodzi do etapu.

## Etap 0 — środowisko

Szkielet repozytorium, dokumentacja i CI. Bez rozgrywki.

Odbiór:

- Projekt Godot 4.7.x (GDScript) importuje się headless bez błędu.
- `project.godot`: Forward+ na desktopie i na mobile, Compatibility na web, fizyka Jolt, orientacja sensor landscape, scena główna `scenes/main.tscn`.
- Uruchomienie pokazywało oświetloną płaszczyznę i napis „TANKI – etap 0”. Etap 1 zastąpił tę atrapę areną. Napis nie wraca.
- `tests/smoke.gd` kończy się `SMOKE_OK`.
- CI na push i pull request: import, smoke, eksport Windows x86_64 oraz jednowątkowy Web, oba jako artefakty.
- Na `main`: web idzie na GitHub Pages, zip Windows jest podpinany do prerelease’u `latest` ze stałym adresem pobrania.
- Są LICENSE (MIT, Piotr Michałowski), README po polsku, `docs/DESIGN.md`, ten plan i `AGENTS.md`.
- W etapie 0 nie było ruchu czołgu, strzału, bloków, wrogów, sieci, menu ani dźwięku. Rozgrywka zaczyna się w etapie 1.

## Etap 1 — prototyp

Zrobione. Jedna scena, w której da się jeździć, strzelać i zostawić gruz. Szczegóły sterowania i reguł są w [DESIGN.md](DESIGN.md).

Odbiór:

- Oryginalny model czołgu gracza jedzie po podłożu.
- Kamera z trzeciej osoby trzyma się za czołgiem.
- Sterowanie dotykiem oraz klawiaturą i myszą. Na desktopie da się testować sterowanie dotykowe myszą (emulacja jest włączona od etapu 0).
- Na siatce kafelek stoi kilka bloków, w tym co najmniej cegła.
- Pocisk trafia w blok. Cegła rozpada się na swoje kafelki.
- Kafelki lecą jako tymczasowe ciała fizyczne, potem zamierają i zostają w danych mapy. Nie znikają po czasie. Odjazd i powrót w tej samej sesji wciąż pokazuje gruz.
- Zapis na dysk między uruchomieniami nie jest wymagany.
- Nadal nie ma pełnego katalogu kształtów, pełnej mapy, bazy z orłem, AI, sieci, menu ani dźwięku.
- `tests/stage1.gd` kończy się `STAGE1_OK`: ta sama trafiona cegła daje te same kafelki gruzu, stal i podłoga nie pękają, a strzał w arenie zostawia gruz.

## Etap 2 — katalog bloków

Rodzina kształtów i materiałów, złożona w MagicaVoxel i wczytana do gry.

Odbiór:

- Typy: cegła, stal, woda, krzak, lód. Zachowanie jest opisane w `docs/DESIGN.md`.
- Podstawowy blok cegły to 3×3×3 kafelki. Oprócz niego są: płyty, połówki, narożniki, kolumny, blanki i belki na więcej niż jednej komórce.
- Na modelach widać dekoracje: spoinę, wyszczerbione cegły, nity, pęknięcia, mech. Nie każdy kształt musi mieć wszystkie dekoracje; katalog ma je jako warianty, nie jako jeden przeładowany model.
- Źródła `.vox` leżą w `assets/voxels/` i są importowane do sceny. Gra nie składa tych kształtów z ręcznie ustawianych kostek w edytorze jako zastępstwa docelowych modeli.
- Assety są oryginalne. Referencje z `docs/reference/` wyznaczają kierunek, nie są teksturą do wklejenia.
- Destrukcja z etapu 1 działa na kafelkach tych kształtów, które mają się kruszyć.

## Etap 3 — mapa, orzeł, AI

Jedna pełna mapa do obrony bazy.

Odbiór:

- Mapa stoi na siatce kafelek i korzysta z katalogu z etapu 2.
- Jest baza z orłem. Zniszczenie orła kończy rozgrywkę porażką.
- Wrogie czołgi (szare, w tym migający czołg bonusowy) są sterowane przez AI i zagrażają orłowi.
- Da się rozegrać krótką obronę lokalnie, bez sieci: gracz, AI, orzeł, gruz zostaje.
- Nadal nie ma kont, matchmakingu ani dedykowanego serwera.

## Etap 4 — multiplayer

Serwer rozstrzyga grę. Klienci jej nie „ustalają po swojemu”.

Odbiór:

- Dedykowany serwer to headless Godot, autorytatywny, na ENet.
- Działa kooperacja dwóch graczy online przeciwko AI w obronie orła.
- Działa PvP.
- Trafienie jest zdarzeniem z serwera. Pozycja, w której gruz się zatrzymuje, wynika z deterministycznych reguł na liczbach całkowitych, więc klienci widzą ten sam układ bez dociągania fizyki po sieci.
- Budżet latających kafelek z `docs/DESIGN.md` jest egzekwowany, żeby salwa nie mnożyła ciał fizycznych bez limitu.
- Nakama (konta, matchmaking) nie zamyka tego etapu. Wchodzi później, osobną zgodą, gdy serwer ENet już działa. Do odbioru etapu 4 wystarczy połączenie z serwerem bez konta Nakamy.

## Etap 5 — szlif

Gra, którą da się uruchomić bez edytora i bez znajomości repozytorium.

Odbiór:

- Menu (start, wybór trybu, wyjście) zamiast wchodzenia prosto w scenę prototypu.
- Oryginalny dźwięk. Żadnych sampli z Tank 1990.
- iOS przez TestFlight, budowany na runnerze macOS.
- Build web i Windows z etapu 0 nadal przechodzą CI.
- Android pozostaje platformą pierwszej kategorii: preset i instrukcja budowy są, nawet jeśli właściciel nie ma telefonu z Androidem i sprawdza grę na Windowsie oraz w Safari na iPhonie.
