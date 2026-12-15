# Projekt TANKI

Ustalenia z briefu. Ten dokument opisuje decyzje. Nie jest pozwoleniem, żeby budować rzeczy z późniejszego etapu w [PLAN.md](PLAN.md). Etap 1 (arena testowa) jest zrobiony. Etap 2 i dalsze czekają na osobną zgodę.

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
| Krzak | Zasłona. W etapie 1 czołg go nie przejeżdża, pocisk go kasuje w polu 3×3 m. |
| Lód | Wygląd lodu. Ślizg jest później. Na razie pęka jak cegła i zatrzymuje czołg. |
| Orzeł | Nie pęka. Czołg go nie przejeżdża. |

Ściany chunków mają culling wspólnych ścian między pełnymi kafelkami, z vertex AO na widocznych krawędziach. Atlas 64 px w `assets/textures/voxel_atlas.png` dostarcza wariantów płyt cegły, kamienia i stali; shader wybiera wariant oraz odcień z deterministycznej pozycji wokselu, dzieląc lico kafelka na siatkę 4×4. Podłoga jest osobno: gładka, ciemna, ze słabą siatką. Jeden chunk to jedna siatka i jeden collider (24 m). Przebudowuje się tylko chunk trafienia i sąsiedni chunk, jeśli zmiana wypada na jego granicy. Pozostałe materiały korzystają z tekstur w `assets/textures/`.

## Katalog kształtów (etap 2)

Połówka to dwie z trzech warstw kafelków. Trójki nie da się przeciąć równo na pół.

| Kształt | Kafelki |
| --- | --- |
| Pełny | wszystkie 27 |
| Połówka góra / dół | warstwy y 1–2 albo y 0–1 |
| Połówka lewo / prawo | kolumny x 0–1 albo x 1–2 |
| Narożnik | x 0–1 i z 0–1, cała wysokość |
| Słup | środkowa kolumna, 3 kafelki |
| Schody | stopień wzdłuż x: wysokość nie większa niż x |
| Wyszczerbiony | pełny bez trzech kafelków |
| Pęknięty | bez co drugiego kafelka górnej warstwy |

Te same kształty stoją z cegły, kamienia, stali i krzaka. Woda, lód i orzeł używają tej samej siatki. Ściany areny mieszają kształty. Pas, w który celuje czołg na starcie, zostaje pełną cegłą, żeby strzał z etapu 1 nadal trafiał w mur.

Podłoga areny to osobny typ, nie element katalogu. Stoi w warstwie bloków `y = 0`, nie pęka i nie jest wodą, krzakiem ani lodem.

## Gruz

Trafiony blok rozpada się na kafelki. Kafelki lecą i **zostają na zawsze** jako gruz. Nie są efektem cząsteczkowym, który znika.

Zrobione w etapie 1 (lot i zatrzymanie). Zgodność klientów zostaje na etap 4:

- Dane mapy są pocięte na chunki. Każdy blok ma maskę kafelek, które jeszcze stoją.
- Statyczne chunki mają vertex AO. Sąsiednie pełne kafelki nie emitują wspólnej, ukrytej ściany. Widoczne materiały nadal wybierają własny wariant atlasu z pozycji kafelka.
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

## Etap 1 — skala

1 kafelek = 1 m. 1 blok = 3×3×3 kafelki = 3 m. Czołg ma około jednego bloku (ok. 3 m długości). Arena testowa ma 84×84 bloki, czyli 252×252 m.

Ściany mają 9–27 m wysokości (3–9 bloków) i 6–15 m grubości (2–5 bloków). Między dwiema liniami muru jest około 100 m otwartej przestrzeni. Są przerwy, blanki i nierówna korona. Kamera stoi wyżej i dalej niż na małej arenie, z węższym polem widzenia, plus lekka mgła odległości.

## Etap 1 — materiały

| Materiał | Wygląd | Pocisk |
| --- | --- | --- |
| Cegła | czerwień, spoina | pęka od poziomu 1 |
| Kamień | szare, nieregularne ciosy | pęka od poziomu 2 |
| Stal | nitowane panele | pęka od poziomu 3 |
| Krzak | zielone kafelki liści | każdy poziom, tylko pole 3×3 m |
| Podłoga | ciepła ziemia | nie pęka |
| Gruz | niska sterta | nie odbudowuje muru |

Każdy blok ma czytać się jako 27 małych kafelków: faza i przyciemnienie krawędzi, lekka zmiana koloru, vertex AO. To nie są gładkie pudła z jedną teksturą.

## Etap 1 — moc pocisku

Poziom jest stałą do testów. Klawisze 1, 2 i 3 ustawiają go wprost. Później podnosi go pistolet, o jeden poziom na podniesienie (1→2→3), a nie od razu na maksimum. Gwiazdki odpowiadają za szybkostrzelność i liczbę pocisków naraz, nie za przebicie.

Dziura jest na licu ściany i ma około 3 m głębokości.

| Poziom | Otwór na licu | Przebija |
| --- | --- | --- |
| 1 | 3×3 m | cegła, gruz |
| 2 | 6×6 m | cegła, gruz, kamień |
| 3 | 9×9 m | cegła, gruz, kamień, stal |

Materiał, którego poziom nie bierze, daje iskrę i rykoszet. Podłoga nigdy nie pęka. Krzak przy każdym poziomie traci tylko pole 3×3 m.

Zniszczony materiał nie odrasta. Odłamki około 0,22 m rozchodzą się na sąsiednie kafelki i układają w stertę, której środek jest wyższy. Po locie jej woksele trafiają do danych mapy, a chunk łączy je w jedną statyczną siatkę i collider. Czołg przejeżdża po stercie, podnosząc się i pochylając zgodnie z jej wysokością. Kształt, który stracił podparcie, spada i też staje się gruzem. Pełny kafelek cegły, kamienia, stali albo krzaka nadal zatrzymuje czołg. Generator nie stawia kafelka bez podłogi albo kafelka pod nim. Niższe kondygnacje muru są pełne, katalog kształtów widać na koronie.

## Etap 1 — jak się gra

Czołg gracza 1 jest żółto-złoty, złożony z małych wokselów: kadłub, gąsienice, wieża, lufa. Nie jest kalką sprite’a z NES-a. W arenie stoją 2–3 nieruchome czołgi-cele. Trafiony czołg rozpada się na swoje woksele. One zostają na mapie jako ten sam niski, deterministyczny gruz co cegła.

Ruch jest czołgowy, na czterech kursach siatki. W i góra drążka jadą naprzód wzdłuż kadłuba. S i dół drążka cofają prosto, bez obracania czołgu. A, D i boki drążka kręcą kadłub o 90° w miejscu: krótki, gładki obrót, jedno stuknięcie to jeden krok, drugie stuknięcie w trakcie obrotu czeka w kolejce, a przytrzymanie powtarza krok po krótkiej pauzie. Drążek jest kwantowany do czterech stron, z martwą strefą. Kamera zostaje za rufą i dogania kurs z lekkim opóźnieniem. Wieżyczka patrzy tam, gdzie kadłub. Nie kręci się na boki. Lufa unosi się i opuszcza, mniej więcej od −18° do +50°. Z lufy wychodzi krótka, półprzezroczysta linia celowania (kilka metrów prostego toru pocisku).

Sterowanie, to samo w buildzie web (Safari na iPhonie) i na Windowsie:

| | Jazda | Lufa | Strzał |
| --- | --- | --- | --- |
| Dotyk | lewy drążek, cztery strony | prawy drążek, góra i dół | duży przycisk PUUF |
| Klawiatura i mysz | WASD (W naprzód, S wstecz, A/D obrót) | strzałka w górę i w dół, także kółko myszy | spacja albo lewy przycisk |

Na desktopie zostaje emulacja dotyku myszą, więc drążki da się sprawdzić bez telefonu. Licznik (FPS, lecące odłamki, kafelki gruzu, moc pocisku) jest schowany. Otwiera go F3 albo przycisk DBG. Klawisze 1, 2 i 3 ustawiają moc pocisku.

Naraz leci jeden pocisk. Limit i krótki cooldown są stałymi, da się je zmienić w jednym miejscu. Pocisk leci prosto, razem z pochyleniem lufy. Linia celowania powtarza ten tor.

Zniszczone kafelki lecą krótko jako osobne ciała Jolt w kształcie kostek, z obrotem. Jest budżet aktywnych ciał, a zwolnione ciała trafiają do puli; reszta od razu trafia do deterministycznego planu sterty. Po locie kafelki wracają do danych chunka jako gruz. Widok i collider są scalone na poziomie chunka, a każda pozycja gruzu rysuje kostki o boku około 0,28 m z małymi szczelinami, nie cienką płytę. Gruz nie znika. Drugi strzał widzi pola zarezerwowane przez lecące odłamki już w danych, więc dwa wybuchy nie kładą dwóch kafelek w jednym polu.

Przy strzale i przy trafieniu: błysk z lufy, pył, lekkie trzęsienie kamery. Dźwięku jeszcze nie ma. Jest zaczep `Sound.play`, żeby etap 5 podłączył własne sample bez ruszania miejsc wywołania.

Na Windowsie (Forward+) są ciepłe światło, miękkie cienie, ambient occlusion i lekka głębia ostrości. Build web zostaje przy Compatibility, jednym wątku, bez głębi ostrości i bez SSAO. Vertex AO, faza kafelka i mgła odległości są w obu.

## Na później, nie w etapie 1

Bonusy w duchu oryginału są zatwierdzone, ale jeszcze ich nie ma: hełm, łopata, zegar, granat, gwiazdka, życie, pistolet. Grafika ma być własna, nie sprite z NES-a. Pistolet podnosi moc pocisku o jeden poziom na sztukę (1→2→3). Gwiazdka podnosi szybkostrzelność i liczbę pocisków, nie przebicie. Katalog kształtów, woda, lód, orzeł, AI, sieć, menu i dźwięk zostają przy swoich etapach. Krzak jest już w arenie testowej jako materiał do strzału.

## Czego ten dokument nie uruchamia

Etap 2 i dalsze nie są zaczęte. Atrapa z napisem „TANKI – etap 0” została zdjęta. Nie wraca.

## Wersja 0.4.1 — wydajność ścian i gruz

Chunk meshing pomija nieobecne materiały i wspólne ściany pełnych kafelków. Przebudowa nadal obejmuje tylko dotknięty chunk, z sąsiadem wyłącznie przy zmianie na jego krawędzi. Po osiądnięciu gruz jest renderowany jako małe kostki o widocznej grubości. Pomiar stałego widoku i szczegóły optymalizacji są w `docs/PERF_0.4.1.md`; ocenę gotowego dodatku voxelowego opisuje `docs/VOXEL_TOOLS_EVAL.md`.

## Wersja 0.4.0 — wokselowe ściany

Widoczne lica cegły, kamienia i stali dzielą kafelek na siatkę 4×4 powierzchni wokseli. Każdy element wybiera wariant z atlasu `assets/textures/voxel_atlas.png` i dostaje deterministyczne, subtelne zabarwienie z pozycji w mapie. Ściany nadal są dzielone na chunki, a po trafieniu przebudowuje się tylko dotknięty chunk. Krzak ma ciemniejszą krawędź.

Pocisk wycina w ścianie zwężający się, lekko nieregularny krater. Rozmiar zależy od mocy 1/2/3, a zasady odporności materiałów pozostają takie jak wcześniej. Odłamki są małymi ciałami fizycznymi podczas lotu. Po osiądnięciu ich pozycje trafiają do danych mapy jako warstwowa sterta o najwyższym punkcie pośrodku; chunk scala jej widok i collider. Czołg próbuje wysokość sterty oraz pochylenie podwozia podczas jazdy.
