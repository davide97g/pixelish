# Pixelish

Un gioco di "Videogiochi della mia infanzia" (dicembre 2026, un gioco al giorno). Platform ritmico a scorrimento
nel genere di Geometry Dash (2013, RobTop Games), ma tutto suo: un pixel con gli occhi corre da solo sulla musica e
si salta a tempo. Livelli, musica, grafica e nomi originali. Godot 4.7, GDScript, export web single-threaded per itch.io.

## Gioco

- **Un tasto**: il pixel corre da solo; si salta (tenendo premuto salta di fila appena tocca terra). Punte, blocchi,
  pareti: un tocco sbagliato e si riparte dall'inizio (Tentativo N).
- **A tempo**: ogni colonna del livello è un sedicesimo della musica e un salto dura esattamente un movimento, a
  ogni bpm. Le punte cadono sui tempi: si salta sul tempo e si atterra sul tempo dopo.
- **Bolle**: toccando in aria dentro una bolla si risalta. **Molle**: lanciano in alto (o in basso dal soffitto).
- **Portali**: RAZZO (si tiene premuto per salire, si lascia per scendere), CUBO, SU! (gravità rovesciata: si
  corre sul soffitto) e GIU'.
- **Tre livelli**, ognuno con il suo brano:
  1. Pixel Pop (128 bpm, facile).
  2. Gelato al Neon (140 bpm, medio): soffitto e gravità rovesciata.
  3. Turbo Arcobaleno (160 bpm, difficile): razzo a gravità rovesciata, blocchi arcobaleno.
- **Un brano per livello, scritto sul livello**: lungo quanto il livello e diviso nelle stesse sezioni, battuta
  per battuta. Intro, strofa, salita (rullata, riser, la cassa che si ferma) e DROP proprio dove arriva il razzo o
  la parte più dura, finale con l'accordo sul traguardo. Ogni brano rifà un classico di pubblico dominio:
  Pixel Pop è Korobeiniki (canto popolare russo) in dance tamarra in Re minore (128), Gelato al Neon è Per Elisa
  (Beethoven) in trance epica in La minore (140), Turbo Arcobaleno è l'Inno alla gioia (Beethoven) in happy hardcore
  in Re con il piano rave (160). La melodia si sente già in strofa e si accenna nell'intro. La pausa e la
  morte chiudono un filtro "sott'acqua".
- **Effetti a tempo**: atterrare sul battito fa partire un'onda di luce a terra e un anello (8 di fila: "A TEMPO
  x8"); il drop accende un lampo, un pugno di zoom e i raggi che girano dal sole; nei drop il cielo pompa sulla
  cassa. Sfondo, blocchi e linea del pavimento pulsano a tempo.
- **Monete**: 3 per livello, sulle traiettorie più rischiose. Sbloccano 6 skin del pixel (Fragola, Limone,
  Mirtillo, Arancia, Nuvola, Arcobaleno).
- **Doppio salto**: premi di nuovo in aria per un secondo salto (uno per volo, si ricarica a terra); vicino a una
  bolla la pressione va alla bolla. Bot e replay del titolo giocano senza.
- **Pratica**: checkpoint automatici ogni due battute (Z ne mette uno, X toglie l'ultimo), si riparte da lì con la
  musica allineata.
- **Titolo animato**: dietro il menu il pixel gioca da solo il livello scelto (replay registrato dal bot).
- **Classifica della serie** (`scripts/scores.gd`, gioco `pixelish`): 10 punti per punto percentuale migliore di
  ogni livello + 50 per moneta, inviata quando il totale migliora. A fine livello le prime 5 con i nick veri (chi
  non l'ha scelto è "Pixel #TAG") e la tua riga; il nick si sceglie nelle Opzioni ed è lo stesso di tutta la serie.
- **Salvataggio** in `user://pixelish.save`: record, pratica, tentativi, monete, skin, volumi.

## Comandi

- Spazio / freccia su / W / clic / tocco: salto (tieni premuto per saltare di fila, nel razzo per salire).
- Esc / P: pausa. R: ricomincia. Z / X: checkpoint in pratica. M: audio. Frecce nel titolo: livello.
- Gamepad: A salta, Start pausa.

## Come è fatto

- **Fisica** (`scripts/sim.gd`): deterministica a 240 passi al secondo, con le costanti ricavate dal bpm (4 colonne
  per movimento, salto alto 2,15 caselle e lungo un movimento). Il disegno interpola tra i passi: fluido a ogni
  frequenza dello schermo.
- **Livelli** (`scripts/levels.gd`): pezzi da una battuta (16 colonne) scritti come stringhe, messi in sezioni con
  modo, gravità, soffitto e intensità della musica. Nelle sezioni a gravità rovesciata i pezzi si specchiano da soli.
- **Bot** (`scripts/bot.gd`): ogni 1/30 s cerca in profondità, clonando la fisica, una sequenza tieni/lascia che
  sopravviva per 16 colonne (e passi sulle monete). `tools/validate.gd` gli fa giocare tutti i livelli e registra i
  replay in `assets/demo/`, usati dal titolo e dalle catture.
- **Grafica** (`scripts/game.gd`, `scripts/level_view.gd`, `scripts/art.gd`, `shaders/`): stile adesivo al neon,
  sprite SVG scritti nel codice e rasterizzati ad alta risoluzione. Quasi niente si ridisegna in GDScript:
  - **sfondo** in un solo shader (`shaders/sky.gdshader`) disegnato a 960x540 fissi in un SubViewport e ingrandito:
    cielo, nebulosa, stelle, sole synthwave, raggi sul drop, montagne al neon, città con le finestre che si accendono e
    un **equalizzatore** sulla musica vera (`AudioEffectSpectrumAnalyzer` sul bus Music, `Music.bands()`);
  - **pavimento e soffitti**: griglia synthwave in prospettiva che scorre con la camera (`shaders/floor.gdshader`);
  - **livello** costruito una volta come sprite di un atlante (`LevelView`): i blocchi attaccati sono una forma sola
    (16 varianti per i vicini, neon solo sui lati scoperti), con un bagliore sfocato additivo dietro; il neon si accende
    sulla cassa e un'onda di luce corre lungo il livello (`shaders/world.gdshader`, uniform globali `beat`, `drop`,
    `mtime`);
  - **vita**: scia a nastro, alone del pixel, polvere quando corre, fiamme del razzo, il pixel che va in 16 pezzi
    alla morte, portali con anelli che girano, scintille sulle monete, linee di velocità nel razzo e nei drop, vignetta.
  - Il tempo di gioco segue la musica (piccole correzioni verso `Music.position()`), il disegno interpola la fisica.
  - Prestazioni: `?perf` stampa i ms per funzione, `?off=sky,spec,glow,trail,view,floor` spegne quei pezzi.
- **Musica** generata da `tools/music.py` (numpy + scipy, niente campioni, 44,1 kHz stereo): supersaw, basso in
  levare, piano rave, campanelle, cassa (distorta nel turbo), rullate, riser, impatti e piatti, riverbero e delay
  ping-pong, sidechain. Le sezioni le legge da `scripts/levels.gd`: se cambi un livello, rigenera la musica. In gioco
  `scripts/music.gd` (AudioStreamSynchronized + passa basso sul bus Music). Effetti sintetizzati in `scripts/sfx.gd`.

```sh
godot --path .                                                        # gioca
godot --headless --path . --script tools/validate.gd [-- level=pop]   # il bot prova i livelli (dove muore, monete)
godot --headless --path . --script tools/validate.gd -- record        # ... e registra i replay del titolo
godot --headless --path . -- --bot --fast --mute --level=1 --quit-after=80   # bot dal vivo nel gioco
uv run --with numpy --with scipy python tools/music.py                # rigenera la musica
mkdir -p build/web && godot --headless --path . --export-release Web build/web/index.html
```

Le catture non aprono finestre: la build web gira in Chrome senza finestra (agent-browser) e manda le immagini a
`tools/capture_server.py`, che le scrive in `build/`.

```sh
tools/capture.sh "start&replay&level=1&skip=16&shot=build/shots/x.png&shot-at=2.5&mute&fresh"
tools/shots.sh                                                        # titolo + punti dei tre livelli
```

Parametri (riga di comando dopo `--` o nell'URL web): `level=0..2`, `start`, `practice`, `bot`, `fast` + `speed=`,
`mute`, `fresh`, `replay` (gioca il replay registrato), `skip=<battuta>`, `shot=` + `shot-at=`, `quit-after=`,
`ui=options`, `skin=`, `allskins`, `demomusic`, `debug`.

Storia delle versioni in `VERSIONI.md`, crediti in `CREDITS.md`.
