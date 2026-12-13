# TANKI

TANKI to autorska gra 3D na telefony: czołg z kamery za plecami, świat złożony z wokseli. Projekt osobisty Piotra Michałowskiego.

## Hołd, nie kopia

TANKI jest oryginalnym hołdem dla gry Tank 1990 (Battle City) z NES-a i Pegasusa. Nie jest portem, remakiem ani kopią. Nie używamy sprite’ów, nazw poziomów, układów map ani dźwięków Namco. Modele, nazwy, mapy i dźwięki powstają od zera.

## Stan

Etap 0: środowisko projektu. Po uruchomieniu widać oświetloną płaszczyznę i napis „TANKI – etap 0”. Rozgrywki jeszcze nie ma.

- Plan etapów i kryteria odbioru: [docs/PLAN.md](docs/PLAN.md)
- Ustalenia projektowe: [docs/DESIGN.md](docs/DESIGN.md)
- Zasady dla agentów kodujących: [AGENTS.md](AGENTS.md)

## Wymagania

- [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) w wariancie standardowym (GDScript, nie .NET)
- Wersja jest zapisana w [`.godot-version`](.godot-version). Nowsze łatki 4.7 są dozwolone dopiero po zmianie tego pliku i szablonów eksportu.

## Uruchomienie lokalnie

1. Zainstaluj Godot 4.7.2.
2. Sklonuj repozytorium.
3. W Godocie wybierz Import i wskaż `project.godot` (albo otwórz ten plik).
4. Naciśnij F5.

Z linii poleceń, gdy `godot` jest w `PATH`:

```bash
godot --headless --path . --import
godot --path .
```

Test bez okna:

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/smoke.gd
```

Ostatnia linia przy sukcesie to `SMOKE_OK`.

## Gotowe buildy

CI przy każdym pushu i pull requeście importuje projekt, odpala test i buduje:

- Windows x86_64 (zip)
- Web, jednowątkowy, żeby działał na GitHub Pages bez nagłówków COOP/COEP i w Safari na iPhonie

Artefakty są przy danym uruchomieniu w zakładce Actions.

Stałe adresy z gałęzi `main`:

- Gra w przeglądarce: <https://p5vhtbygy5-cell.github.io/TANKI/>
- Windows x86_64: <https://github.com/p5vhtbygy5-cell/TANKI/releases/download/latest/TANKI-windows-x86_64.zip>
- Strona wydania `latest`: <https://github.com/p5vhtbygy5-cell/TANKI/releases/tag/latest>

Wydanie `latest` jest prereleasem. Adres pliku się nie zmienia; CI podmienia zip przy kolejnych commitach na `main`.

Build web używa renderera Compatibility (WebGL 2). Tak działa eksport web w Godot 4.7. Windows i przyszły Android używają Forward+. Szczegóły są w [docs/DESIGN.md](docs/DESIGN.md).

Jeśli strona Pages zwraca 404, w repozytorium trzeba raz ustawić **Settings → Pages → Build and deployment → Source: GitHub Actions**. Token CI nie ma uprawnień administratora, żeby zrobić to sam.

Jeśli wydanie Windows nie powstaje, w **Settings → Actions → General → Workflow permissions** wybierz **Read and write permissions**.

Android i iOS (TestFlight) nie są w etapie 0. Właściciel testuje na Windowsie oraz w Safari na iPhonie.

## Struktura

| Katalog | Po co |
| --- | --- |
| `scenes/`, `scripts/` | Sceny i GDScript |
| `assets/voxels/` | Źródła MagicaVoxel (`.vox`), od etapu 2 |
| `server/` | Dedykowany serwer, etap 4 |
| `tests/` | Testy headless |
| `docs/` | Plan, projekt, referencje wyglądu |
| `build/` | Lokalny wynik eksportu, nie wchodzi do gita |

## Licencja

MIT. Copyright (c) 2026 Piotr Michałowski. Treść: [LICENSE](LICENSE).
