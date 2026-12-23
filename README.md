# Moria Pixel Test (Godot 4)

Kleines Testprojekt: eine grosse dunkle Halle mit deinem Pixel-Boden,
zwei Saeulenreihen, blauen Kristall-Lichtern und einer Third-Person-Figur.

## Starten
1. Godot 4 öffnen, "Importieren" wählen und die Datei `project.godot` auswählen.
2. Beim ersten Öffnen importiert Godot die Texturen automatisch (ein paar Sekunden).
3. Mit F5 starten.

## Steuerung
WASD laufen, Shift rennen, Leertaste springen, Maus dreht die Kamera,
Esc gibt die Maus frei, Klick fängt sie wieder ein.

## Anpassen (oben in `main.gd`)
- `FLOOR_TEXTURE`: `boden_a_flach.png` (flache Backstein-Steine) oder `boden_b_kante.png` (Steine mit Kanten)
- `TILE_METERS`: wie viele Meter eine Kachel deckt. Kleiner = feinere Pixel.
- `HALL_SIZE`, `PILLAR_HEIGHT`, `PILLAR_SPACING`: Grösse der Halle und der Säulen.

## Pixel-Look
Der Boden nutzt Nearest-Filter, damit die Pixel hart bleiben. Wenn Texturen im
Abstand flimmern, stelle in `main.gd` bei `texture_filter` auf `TEXTURE_FILTER_NEAREST`.

## Nächste Schritte
- Platzhalter-Kapsel in `player.gd` durch dein Zwergen-Modell ersetzen
- Saeulen, Statuen, Treppen als echte Modelle einsetzen (aus Blender)
- Normal-Map für den Boden ergänzen, damit die Steine im Licht Tiefe bekommen

## Säulen
Der Pfeiler im Spiel nutzt das FBX `models/sm_dw_pillar_a.fbx` mit der grauen HD-Pixeltextur
`textures/saeule_stein_hd_grau.png` (1024x1024, Nearest-Filter). Das Modell wird auf
`PILLAR_HEIGHT` skaliert; die Kollision wird aus seinen Mesh-Abmessungen abgeleitet.
Der Texturgenerator `tools/make_saeule.py` kann die Textur neu erzeugen.

## Wände (Felswand)
Die Halle hat eine Felswand aus zwei Cave-Modellen (`models/fels_a.obj`, `models/fels_b.obj`),
die aus deinen Bannerlord-FBX-Dateien umgewandelt wurden. `main.gd` stellt sie abwechselnd
nebeneinander, dehnt sie leicht auf die Wandlänge und setzt eine dunkle Füll-Wand dahinter
(schließt Lücken, trägt die Kollision). Anpassen oben in `main.gd`:
- `WALL_H`: Höhe der Wand (30 m)
- `ROCK_DEPTH`: wie weit der Fels in die Halle ragt (1.0 = Original, kleiner = flacher)
- `ROCK_OVERLAP`: Überlappung der Stücke
- `ROCK_SINK`: wie tief die Stücke im Boden stehen (verhindert Lücken am Boden)
Die Kollision folgt der sichtbaren Felsfläche; dahinter steht eine Füll-Wand.
Die Stein-Textur ist `textures/saeule_stein.png` (dunkelgrau, kachelt automatisch).
Die frühere, selbst erzeugte Wand gibt es noch: `python3 tools/make_saeule.py --wand`.


## Stand Dezember 2026
- Zwergen-Bergfestung im Matterhorn (Gelaendemodell © swisstopo), Steinbruecke, verschneites Tal mit Tannen, Nachthimmel mit Mond und Wolken
- Eingangshalle und riesige Markthalle mit Marktstaenden, blauem Laeufer und einem begehbaren Steinhaus (`markt.gd`)
- Steinhaus mit Tuer, die sich oeffnet, Innenraum und Keller-Hoehle mit Bettnische, Kerzen-Kronleuchter, Buecherregal und Haengematte
- Spielfigur: EthrA-Zwerg aus Teilen (`ethra_zwerg.gd`, `player.gd`)
- Quellen und Lizenzen der fremden Dateien: siehe `CREDITS.md`
- Hilfsskripte zum Erzeugen von Texturen und Modellen: Ordner `tools/`
