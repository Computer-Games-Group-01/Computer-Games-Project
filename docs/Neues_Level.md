# Neues Level anlegen

Ein Level liefert nur Inhalt und Daten. Simulation, Kamera, Regeln und HUD kommen von
selbst dazu.

Die Beispiele nutzen `level_03`. Für andere Level die Nummer anpassen.

Ein Level besteht aus zwei Dateien:

- `level_03.tscn`: die Szene, also das, was man sieht
- `level_03.tres`: der Steckbrief (Name, Regeln, Verweis auf die Szene)

## 1. Ordner und Szene anlegen

1. Im **FileSystem**-Dock (unten links) Rechtsklick auf `levels` →
   **Create New → Folder…** → `level_03`.
2. Rechtsklick auf `levels/level_base.tscn` → **New Inherited Scene**.
3. Im **Scene**-Dock (oben links) den obersten Knoten `LevelBase` in `Level03`
   umbenennen.
4. **Strg+S** → im Ordner `level_03` als `level_03.tscn` speichern.

Nicht ein fertiges Level duplizieren, sonst wandern Gegner und Deko mit.

## 2. Steckbrief anlegen

1. Rechtsklick auf den Ordner `level_03` → **Create New → Resource…**
2. Im Suchfeld `LevelInfo` eingeben, auswählen, als `level_03.tres` speichern.

## 3. Steckbrief ausfüllen

`level_03.tres` anklicken. Rechts im **Inspector** stehen die Felder.

Pflicht:

- `Display Name`: z. B. `Level 3`
- `Scene Path`: über das Ordner-Symbol `level_03.tscn` auswählen

Optional:

- `Required Rescue Ratio`: Anteil der Boids, der für einen Sieg gerettet werden muss
  (`0.5` = die Hälfte)
- `Field Rules`: Grenzen für die Felder des Spielers. Leer = Standardregeln.
- `Start Items`: Items, die man zu Beginn hat. Auf `Dictionary` klicken, eine Datei aus
  `systems/player/item_types/` in **New Key** ziehen, bei **New Value** die Anzahl
  eintragen, dann **Add Key/Value Pair**.
- `Min Rescued To Advance`: so viele gerettete Boids braucht die Taste **N**.
  `0` = geht immer.

## 4. Szene und Steckbrief verbinden

1. `level_03.tscn` öffnen und den obersten Knoten `Level03` anklicken.
2. `level_03.tres` aus dem FileSystem-Dock in das Feld `Info` im Inspector ziehen.
3. **Strg+S**.

## 5. Größe und Wasserlinie

Alles am obersten Knoten `Level03`, im Inspector:

- `World Rect`: Größe des Levels (Kameragrenzen und Bereich der Boids). `x` und `y` auf
  `0` lassen, `w` ist die Breite, `h` die Höhe. Voreingestellt: 6400 × 3600.
- `Has Water Surface`: anhaken, wenn oben Himmel sein soll.
- `Water Surface Y`: Höhe der Wasserlinie (blaue Linie im Editor). Nur mit
  `Has Water Surface`.

## 6. Start und Ziel setzen (Pflicht)

1. `entities/zones/spawn_zone/spawn_zone.tscn` aus dem FileSystem-Dock **auf den Knoten
   `Spawns`** im Scene-Dock ziehen.
2. `entities/zones/rescue_zone/rescue_zone.tscn` **auf den Knoten `Goals`** ziehen.
3. Beide im 2D-Fenster an ihren Platz schieben (**W** = Verschieben). Anfangs liegen sie
   übereinander oben links.

Einstellungen im Inspector:

- SpawnZone: `Boid Count` (Anzahl) und `Radius` (Startbereich)
- RescueZone: `Radius` (Zielbereich) und die Werte unter `Pull` (Anziehung)

Mehrere Spawns sind möglich. Der **erste** ist die oberste SpawnZone im Scene-Dock:

- Die Kamera startet dort.
- Wer mit **N** aus dem vorherigen Level kommt, bekommt dort genau so viele Fische, wie er
  gerettet hat. Der `Boid Count` dieser Zone gilt dann nicht (er gilt bei F6 und im ersten
  Level). Die anderen Spawns bleiben unverändert.

### Rohr als Ziel

Statt der RescueZone kann `entities/zones/pipe_zone/pipe_zone.tscn` auf `Goals` gezogen
werden. Eine vorhandene RescueZone dann löschen, sonst zählen beide.

- Der Ursprung ist die Mitte der Öffnung, das Rohr läuft nach rechts.
  Andere Richtung: `Scale x` auf `-1` (links) oder `Rotation` auf `90` (unten).
- `State`: `Blocked` (Standard) hat ein Gitter und zählt nicht, `Open` saugt ein und zählt.
  Im Spiel öffnet vorerst die Taste **O** alle Rohre (Kind-Knoten `OpenOnKey`).
- `Length`: so einstellen, dass das Rohr bis zum Levelrand reicht.
- `Radius`: Reichweite des Strudels vor der Öffnung (Halbkreis im Editor).
- `Suction Speed`, `Suction Ramp`, `Swirl`: Stärke, Verlauf und Drall des Sogs.
- Die Öffnung mindestens 400 px vom Levelrand und frei von Wänden platzieren.

### Rohr als Ausgang (statt SpawnZone)

`entities/zones/pipe_spawn/pipe_spawn.tscn` auf `Spawns` ziehen. Es ist eine SpawnZone, die
ihre Fische nacheinander ausspuckt.

- Damit die mitgenommenen Fische hier herauskommen, muss es der **erste** Spawn sein: im
  Scene-Dock ganz nach oben ziehen (oder die bisherige erste SpawnZone löschen).
- Der Ursprung ist die Mitte der Öffnung, das Rohr läuft nach **links**, die Fische kommen
  nach rechts heraus. Andere Richtung: `Scale x` auf `-1` (nach links) oder `Rotation` auf
  `90` (nach unten).
- `Length`: so einstellen, dass das Rohr bis zum Levelrand reicht.
- `Boid Count`: gilt nur ohne mitgenommene Fische (F6, erstes Level).
- `Start Delay`, `Boids Per Second`: Wartezeit und Tempo.
- `Eject Speed`, `Jet Reach`, `Spread`: Stärke, Weite und Breite des Wasserstrahls (Fächer im
  Editor).
- Vor der Öffnung etwa 400 px frei von Wänden lassen.

## 7. Wände malen

1. `Terrain/Walls` anklicken.
2. Unten das **TileMap**-Panel öffnen, Tab **Terrains**.
3. `Wall` wählen und im 2D-Fenster malen. Rechtsklick löscht.

Jede bemalte Kachel ist eine Wand. `WallCollision` nicht anfassen, das wird beim Start
berechnet.

Optionales Hintergrundbild: `Terrain/Background` anklicken und ein Bild in `Texture`
ziehen.

## 8. Gegner, Netze, feste Felder (optional)

Jeweils die `.tscn` aus `entities/` auf den passenden Knoten ziehen:

- `Enemies`: Anglerfisch oder Schwertfisch
- `Obstacles`: `net_obstacle.tscn`. Für eine Falle zusätzlich `Box Texture` setzen
  (`assets/obstacles/net_collisionbox.png`).
- `Fields`: `black_hole.tscn` oder `gravity_field.tscn`

Schwertfisch auf einem Pfad:

1. Rechtsklick auf `Enemies` → **Add Child Node** → `Path2D`.
2. Den Pfad im 2D-Fenster mit dem Werkzeug **Add Point** zeichnen.
3. Beim Gegner `Movement Mode` auf `Path` stellen und den Pfad bei `Path` zuweisen.

### Strömung

Zieht die Boids an einem Pfad entlang und lässt sie am Ende wieder los.

1. `entities/zones/current_zone/current_stream.tscn` auf den Knoten `Fields` ziehen und an
   den Anfang schieben. Sie bringt einen geschwungenen Beispielpfad mit.
2. Den Knoten `CurrentStream` auswählen. Oben in der 2D-Leiste erscheinen die Pfad-Werkzeuge:
   **Select Points** (Punkte verschieben), **Select Control Points** (Kurven biegen),
   **Add Point** (Pfad verlängern), **Delete Point**.
3. Das Wasser fließt vom ersten zum letzten Punkt (Pfeile im Editor).

Einstellungen im Inspector:

- `Width`: Breite. Kurven nicht enger zeichnen als die halbe Breite.
- `Speed`: Tempo des Wassers, kommt zum eigenen Schwimmen dazu.
- `Grip`: wie fest sie die Fische in der Mitte hält (0 = locker, 1 = fest).
- `Fade`: Strecke, auf der sie am Anfang packt und am Ende loslässt.
- `Active`: aus = keine Wirkung und unsichtbar (für spätere Schalter).

Beachten: nicht durch Wände führen, den Pfad nicht selbst kreuzen und `Scale` auf 1 lassen.
Gegner werden nicht mitgezogen. Nach **Strg+D** teilen sich Kopie und Original den Pfad: beim
Feld `Curve` Rechtsklick → **Make Unique**.

## 9. Deko

`level_base` bringt Beispiel-Deko in `BackgroundAssets` und `ForegroundAssets` mit.

- Alles ausblenden: Augen-Symbol neben dem Container anklicken.
- Oder die einzelnen Sprites verschieben bzw. ausblenden.

Beide Container sind 5-fach vergrößert. Netze, Gegner und Zonen gehören nicht hinein.

Die Container unter `Level03` nicht umbenennen und nicht verschieben (Position bleibt
0, 0).

## 10. In die Reihenfolge eintragen

1. `levels/level_list.tres` anklicken.
2. Im Inspector `Levels` aufklappen → **Add Element**.
3. `level_03.tres` in das neue Feld ziehen. Die Reihenfolge in der Liste ist die
   Spielreihenfolge.
4. **Strg+S**.

## 11. Testen

- **F6**: startet das geöffnete Level direkt
- **F5**: startet das Spiel ab Level 1
- **N**: nächstes Level
- **R**: Level neu starten (das Tutorial beginnt dann von vorn)
- **O**: blockierte Rohre öffnen

## Tutorial-Level: Texte und Ablauf

`levels/level_tutorial/` ist ein Level mit geführtem Start. Es zeigt, wie man Texte und
Schritte in ein Level einbaut. Jedes Level kann das auch, ohne etwas an anderen Levels zu
ändern.

**Bausteine**

- `TutorialRunner` (`systems/tutorial/tutorial_runner.tscn`): Kindknoten des Levels. Er spielt
  die Schritte nacheinander ab, sobald das Level läuft. Hat ein Level ihn nicht, passiert nichts.
- `TutorialSequence` (`.tres`): die Liste der Schritte. Sie wird im Inspector des Runners bei
  `Sequence` eingetragen.
- Schritte (jeweils eine Ressource in der Liste):
  - `DialogStep`: zeigt Textzeilen. Eine Zeile ist ein `DialogLine` mit `Text`, optional
    `Voice` (Sprachaufnahme) und `Min Time`.
  - `WaitSecondsStep`: wartet eine Zeit.
  - `SetEnabledStep`: schaltet eine Eigenschaft eines Knotens im Level um (`Target` ist der
    Pfad ab dem Level, z. B. `Obstacles/Bounds`, `Property` z. B. `enabled`).
  - `WaitItemsUsedStep`: wartet, bis die genannten Felder benutzt wurden (`gravity`, `black_hole`).
  - `WaitBoidsNearStep`: wartet, bis genug Boids nahe an einem Knoten sind (z. B. am Rohr).
  - `WaitPipeOpenStep`: wartet, bis ein Rohr offen ist.
  - `WaitActionStep`: wartet auf einen Tastendruck (`Action`, z. B. `swarm_next` für Tab).
    Die Taste muss vorher freigeschaltet sein.
  - `FocusCameraStep`: fährt die Kamera zu einem Knoten.
  - `SetLockedStep`: sperrt Tasten oder gibt sie frei (siehe „Tasten sperren und freischalten").
  - Die Wartenden (`WaitItemsUsedStep`, `WaitBoidsNearStep`, `WaitPipeOpenStep`) haben `Hint`:
    ein Text, der unten stehen bleibt, solange der Schritt wartet. So weiß der Spieler, was
    jetzt zu tun ist. `WaitItemsUsedStep` zählt alles seit Levelbeginn; mit `Only After Start`
    zählt nur, was nach dem Schritt passiert.
- `BoundsZone` (`entities/zones/bounds_zone/`): ein Kasten, der den Schwarm festhält, solange
  `Enabled` an ist (gestrichelte Linie). Nicht drehen und nicht skalieren, die Größe steht
  bei `Size`.

**Ein Tutorial in ein Level einbauen**

1. `systems/tutorial/tutorial_runner.tscn` als Kind des Levels einfügen.
2. Im Inspector bei `Sequence` **New TutorialSequence** wählen, speichern (z. B.
   `tutorial_sequence.tres` im Levelordner).
3. Bei `Steps` Elemente hinzufügen und den Typ wählen. Die Reihenfolge ist der Ablauf.
4. Texte: in einem `DialogStep` bei `Lines` Elemente hinzufügen, je ein `DialogLine`.
   Lieber kurze Zeilen als lange. Leertaste/Enter springt weiter.
5. Zum Festhalten des Schwarms eine `BoundsZone` unter `Obstacles` legen und mit einem
   `SetEnabledStep` (`Enabled = false`) später freigeben.
6. Soll ein Rohr erst am Ende aufgehen: am `PipeZone` `Open With Key` ausschalten und mit einem
   `SetEnabledStep` (`Property = open_with_key`, `Value = true`) wieder einschalten.

**Tasten sperren und freischalten**

Damit ein Level nicht mit allen Tasten auf einmal beginnt, gibt es `InputLock`: einen Knoten
vom Typ `Node` mit dem Skript `components/input_lock/input_lock.gd` als Kind des Levels
anlegen und `InputLock` nennen.

1. Im Inspector bei `Locked` die Tasten ankreuzen, die in diesem Level **nicht** gehen sollen
   (Teilen, Mergen, Tab, Rechtsklick, Q/E, Enter, ...).
2. Ein Level ohne `InputLock` sperrt nichts. Die späteren Levels schalten also nach und nach
   frei, indem sie weniger ankreuzen.
3. Mitten im Level freischalten: ein `SetLockedStep` (`Actions` ankreuzen, `Locked` aus).
   Ein Dialog dazu erklärt die Taste, dann folgt der Schritt.

Beim Verlassen des Levels (Levelwechsel, R) sind alle Tasten sofort wieder frei. Der Hilfetext
unten links im HUD nennt weiterhin alle Tasten.

Ein neuer Schritt ist ein neues Skript mit `extends TutorialStep` (`start`, `is_done`, `finish`).
Dinge, die er sich merken muss, kommen in `runner.data`, nicht in eigene Variablen.

## Wenn etwas nicht klappt

- Gelbes Warndreieck am obersten Knoten: Maus darüber halten, dort steht, was fehlt
  (`Info`, `Scene Path`, Spawn oder Ziel). Bleibt es, obwohl alles stimmt:
  **Scene → Reload Saved Scene**.
- Keine Boids: Gibt es eine SpawnZone? Wurden 0 Fische mitgenommen?
- Fische kommen im Ziel nicht an: Liegt die RescueZone unter `Goals`? Ist das Rohr noch
  blockiert (Taste **O**)?
- Beim Levelwechsel (**N**) läuft ein Übergang mit Rohr-Tunnel und Zahlen zum Level. Dafür muss im Level nichts eingestellt werden.
- Mitgenommene Fische kommen nicht aus dem Ausgangsrohr: Ist es der oberste Spawn im
  Scene-Dock?
- **N** führt nicht zum neuen Level: Steht die `.tres` in `level_list.tres`?
