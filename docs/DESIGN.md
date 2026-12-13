# Projekt TANKI

Ustalenia z briefu etapu 0. Ten dokument opisuje decyzje. Nie jest pozwoleniem, żeby je budować przed etapem z [PLAN.md](PLAN.md).

## Czym jest ta gra

TANKI to mobilna gra 3D, oryginalny hołd dla Tank 1990 (Battle City) na NES/Pegasusa. Duch: krótkie starcie czołgów, mapa z bloków, baza do obrony. Wykonanie: własne, w wyższej rozdzielczości, z kamerą za czołgiem, a nie z rzutu z góry na sprite’y.

Właściciel testuje na komputerze z Windows oraz w Safari na iPhonie. Telefonu z Androidem nie ma. Android jest mimo to platformą pierwszej kategorii (natywny eksport w późniejszym etapie). iOS wchodzi przez TestFlight na runnerze macOS, w etapie 5. Do tego czasu iPhone ogląda build web.

## Silnik

- Godot **4.7.2 stable** (pin w `.godot-version`). Brief mówił o 4.7; 4.7.2 jest aktualną łatką tej linii i nie zmienia projektu. Nie schodzimy na 4.6 ani niżej.
- GDScript. Bez C# — eksport web w Godot 4 i tak nie obsługuje C#.
- Fizyka 3D: **Jolt Physics**, ustawione wprost. `DEFAULT` w 4.7 oznacza dziś GodotPhysics3D, nie Jolt, więc zostawienie domyślnej wartości byłoby innym silnikiem.
- Renderer **Forward+** na desktopie i na mobile. Cel: nowoczesne, mocniejsze telefony.
- Znane ograniczenie silnika, nie zmiana decyzji: dokumentacja Godot 4.7 mówi, że Forward+ na telefonie działa, ale jest słabo zoptymalizowany wobec renderera Mobile. Zostajemy przy Forward+, tak jak w briefie. Przejście mobile na renderer Mobile wymaga osobnej zgody.
- Web nie umie Forward+. Godot 4.7 nie ma WebGPU; eksport web to WebGL 2 i renderer **Compatibility** (`gl_compatibility`). Build na GitHub Pages i Safari jest tym wariantem. Windows i przyszły Android zostają przy Forward+.

## Obraz

- 3D, kamera z trzeciej osoby za czołgiem.
- Woksele w duchu Tank 1990, w wyższej rozdzielczości niż oryginalne sprite’y.
- Kierunek wyglądu (referencje właściciela, nie assety gry):
  - [look-third-person.jpg](reference/look-third-person.jpg) — widok zza czołgu, ceglane ściany rozsypujące się na małe kostki, woda, krzaki, joystick i przycisk ognia.
  - [look-tanks.jpg](reference/look-tanks.jpg) — żółty gracz 1, zielony gracz 2, szare czołgi wrogów, w tym szary z czerwoną migającą koroną (czołg bonusowy).
  - [look-map.jpg](reference/look-map.jpg) — mapa z góry, baza z orłem na dole.
- Kolory graczy i wrogów bierzemy z tych referencji. Geometria ma być własna, nie kalką sprite’a z NES-a.

Orientacja na telefonie: **sensor landscape** (wartość `4`), czyli krajobraz w obie strony. Viewport projektu to 1280×720, rozciąganie `canvas_items` / `expand`, żeby różne proporcje ekranu dociągały obraz bez pasków na sztywno.

## Mapa i bloki

Mapa stoi na siatce **kafelek**. Podstawowy **blok** to 3×3×3 kafelki, czyli 27 wokseli. Oprócz niego katalog innych kształtów, z mniejszą albo większą liczbą kafelek:

- płyty
- połówki
- narożniki
- kolumny
- blanki
- belki na więcej niż jednej komórce siatki

Dekoracje, jako warianty a nie osobne typy gry: spoina, wyszczerbione cegły, nity, pęknięcia, mech.

Typy i ich rola w grze (własne reguły w duchu oryginału, nie skopiowane mapy):

| Typ | Rola |
| --- | --- |
| Cegła | Pęka od trafienia na kafelki, które stają się gruzem. |
| Stal | Zwykły pocisk jej nie niszczy. |
| Woda | Czołg nie wjeżdża. Pocisk przelatuje. |
| Krzak | Zasłona. Czołg i pocisk przechodzą. |
| Lód | Czołg się ślizga. |

Bloki powstają w MagicaVoxel (`.vox`) i są importowane. Źródła trafią do `assets/voxels/` w etapie 2. W etapie 0 katalogu nie ma.

## Gruz

Trafiony blok rozpada się na kafelki. Kafelki lecą i **zostają na zawsze** jako gruz. Nie są efektem cząsteczkowym, który znika.

Ustalona propozycja techniczna, do realizacji od etapu 1 (lot i zatrzymanie) i etapu 4 (zgodność klientów), nie w etapie 0:

- Dane mapy są pocięte na chunki. Każdy blok ma maskę kafelek, które jeszcze stoją.
- Statyczne chunki są greedy-meshed i mają vertex AO.
- Latający kafelek to tymczasowe ciało fizyczne. Jest na to budżet, żeby seria trafień nie tworzyła nieskończenie wielu ciał.
- Po locie kafelek zamraża się z powrotem w danych chunka.
- W grze sieciowej serwer wysyła zdarzenie trafienia. Miejsce spoczynku gruzu wynika z deterministycznych reguł na liczbach całkowitych, więc każdy klient dostaje ten sam układ bez synchronizowania swobodnej fizyki.

## Multiplayer

Sieć jest w projekcie od początku decyzji, a w kodzie od etapu 4.

- Kooperacja dwóch graczy online przeciwko AI, w obronie orła.
- Osobno PvP.
- Serwer autorytatywny: headless Godot jako dedykowany proces, transport ENet.
- Katalog `server/` jest zarezerwowany na ten serwer. Do etapu 4 zostaje pusty.
- Nakama (konta i matchmaking) jest później, po działającym serwerze ENet. Nie jest częścią odbioru etapu 4.

## Eksport i gdzie to odpalić

| Cel | Renderer | Uwagi |
| --- | --- | --- |
| Windows x86_64 | Forward+ | Zip na prerelease `latest`. Właściciel gra na PC. |
| Web, jeden wątek | Compatibility | GitHub Pages i Safari na iPhonie. Bez COOP/COEP. |
| Android | Forward+ | Preset w późniejszym etapie. Brak telefonu do testu nie zmienia priorytetu platformy. |
| iOS | Forward+ | TestFlight, runner macOS, etap 5. |

Jednowątkowy web jest wolniejszy i nie użyje wątków fizyki. Tak ma być: wielowątkowy build wymaga izolacji cross-origin, której GitHub Pages nie ustawi, i która psuje Safari. Preset `Web` ma `variant/thread_support=false`. Test smoke tego pilnuje.

Kompresja tekstur ETC2/ASTC jest włączona z myślą o Androidzie. Windowsowy preset eksportu pakuje S3TC/BPTC.

Git LFS nie jest włączone. W etapie 0 nie ma dużych binariów. Pliki `.vox` tej skali mieszczą się w zwykłym gicie. LFS wraca do rozmowy, gdy pojawi się plik blisko limitu 100 MB albo ciężki pakiet dźwięku.

## Czego ten dokument nie uruchamia

Etap 0 nie zawiera czołgu, sterowania, strzału, bloków, orła, AI, serwera, menu ani dźwięku. Scena główna jest atrapą, żeby build miał co uruchomić.
