# Boid-System – Überblick für die übrigen Issues

Stand nach #49 („Replace Node based Boid Simulation with Data based Simulation“), 02.12.2026.
Kurz zusammengefasst, was andere Issues über die Boids wissen müssen. Details stehen als `##`-Doku in den Skripten.

## Aufbau

Alles liegt in `game/systems/boids/`:

- `boid_world.gd` – die Simulation. Jeder Boid ist eine Zeile in Packed-Arrays, es gibt keinen Node pro Boid.
- `boid_renderer.gd` – zeichnet alle Boids mit einem MultiMesh pro Fischart. Tote liegen in eigenen Layern dahinter.
- `boid_type.gd` – eine Fischart als `.tres` (Beispiel `types/fish.tres`): Aussehen, Tempo, Schwarmgewichte, Mut, Tote, Tags.
- `boid_effect.gd` – eine zeitweise Änderung als `.tres` (Beispiel `effects/net_trap.tres`).
- `boid.gd` – Ansicht eines Boids für Zonen. Gilt nur während `get_force_on()` und `constrain()`.
- `boid_grid.gd`, `boid_groups.gd` – Nachbarraster und Gruppen (Schwärme bilden sich nach Nähe).
- `flock_settings.gd` – Werte pro Welt (`settings/default_flock_settings.tres`).

## Schnittstelle von `BoidWorld`

- **Erzeugen und Leeren:** `spawn(center, count, radius, type)`, `clear()`
- **Abfragen:**
    - `query_circle(center, radius, perceiver := 0)` – Indizes aller Boids im Kreis
    - `nearest(center, radius, perceiver := 0)` – nächster Boid, Köder zuerst, `-1` = keiner
    - `position_of(i)`, `id_of(i)`, `index_of(id)`, `boid_count()`
- **Ändern:** `kill(indices)`, `rescue(indices)`, `apply_effect(i, effect, target)`, `apply_effect_to_group(group, effect, target)`, `remove_effect(i, effect_id)`
- **Gruppen:** `selected_group`, `select_next_group()`, `group_ids()`, `group_size()`, `group_center()`, `group_velocity()`, `group_radius()`, `group_color()`, `group_courage()`
- **Signale:** `boids_rescued(count)`, `boids_died(count)`
- **Debug:** `reload_settings()`, `types()`, `velocity_of(i)`, `corpse_count()`, `describe(i)`, `profile_usec` (siehe `Debug_Mode.md`)

Wichtig:

- Ein Index gilt nur im selben Frame, danach wird umsortiert. Wer einen Boid über Frames verfolgt, speichert `id_of(i)` und holt den Index mit `index_of(id)` (Beispiel: `net_obstacle.gd`).
- Die `Boid`-Ansicht in Zonen nie speichern, sie wird für jeden Boid wiederverwendet.
- `BoidWorld` liegt bei (0, 0), Boid-Positionen sind Weltkoordinaten.
- Schwarmgewichte, Feldstärke, Mut und Sinktempo einer `BoidType` liest die Simulation beim ersten Spawn dieser Art, Tempo beim Spawn jedes Boids. Werte aus `BoidEffect` liest sie, wenn ein Effekt beginnt oder endet. Änderungen an den `.tres` während des Spiels wirken erst danach, außer man ruft `reload_settings()` auf (macht der Debug-Modus).

## Rezepte

**Neue Fischart:** FileSystem → *Neu → Ressource…* → `BoidType`, Textur und Werte setzen. Im Inspector der `SpawnZone` unter *Boid Type* eintragen. Leer = `default_type` des `BoidWorld`.

**Neues Item oder neuer Zustand:** eine `BoidEffect`-`.tres` anlegen und `boid_world.apply_effect_to_group(boid_world.selected_group, effect, target)` aufrufen. Ohne neuen Code gehen:

- Tempo (`speed_scale`), Schwarmregeln (`flocking`), Feldkräfte (`fields`), weiches Bremsen (`drag`), Einfrieren (`can_move`)
- eigenes Lenken (`steer`: geradeaus weiter, in eine Richtung, zu einem Punkt; Richtung oder Punkt über `target`)
- unsichtbar für Gegner, Gefahren oder andere Boids (`hidden_from`), Köder (`lure`)
- Farbe und Transparenz (`tint`, `alpha`)

Vorschläge für die Items vom Board, nicht abgestimmt: Ghost = `hidden_from` Enemies + `alpha` 0,4 (+ `fields` 0, falls der Gegner sie auch nicht mehr verscheuchen soll). Boost = `speed_scale` 2 + `steer` geradeaus. Pause = `can_move` aus. Join = `steer` zu einem Punkt (Mitte der anderen Gruppe). Bait = `lure` auf einem einzelnen Boid. Spread gibt es schon als Feld `tear_field.tscn` (zieht Boids an, ohne Orbit).

**Neue Zone oder neues Hindernis:** von `BoidZone` oder `Obstacle` erben, `get_reach()` und `get_force_on()` überschreiben, für harte Kollision `solid = true` und `constrain()`. Die Zone meldet sich über die Gruppe `uses_boids` an, `World.load_level()` ruft `setup()`.

## Hinweise zu den offenen Issues aus #89

- **#54 Gegner-Framework:** Von der Simulation nur `query_circle(…, BoidEffect.Perceiver.ENEMIES)`, `nearest(…, BoidEffect.Perceiver.ENEMIES)`, `position_of()` und `kill()` nutzen, wie `enemy_type_01.gd`. Verscheuchen geht über `get_force_on()`. Das wirkt auch auf versteckte Boids, außer ihr Effekt setzt `fields` auf 0.
- **#74 und #31 Levelwechsel:** `World.unload_level()` ruft `BoidWorld.clear()`. Das entfernt Boids, Tote, Gruppen und die gemerkten Fischarten. `World.load_level()` setzt `world_rect` und meldet die Zonen an.
- **#93 Z-Achse:** `BoidWorld` hat `z_index` 3, das Netz 2. Im Renderer liegen tote Boids immer hinter den lebenden (Reihenfolge der Kindknoten).
- **#83 Aufräumen:**
    - `TODO(tilemap)` an drei Stellen entfernen, sobald die TileMap mit Physik da ist (siehe unten).
    - `player_controller.tscn:19` setzt noch `tear_scene`, das es im `PlayerController` nicht mehr gibt (liegt jetzt in `SwarmCommands`).
    - `boid_zone.gd`, `obstacle.gd` und `flock_settings.gd` haben noch deutsche Kommentare.
- **#90 Scaling und #91 Radius der Gravity-Felder:** Felder bekommen Boids in Weltkoordinaten. Wie stark ein Feld wirkt, skalieren zusätzlich `BoidType.field_scale` und `BoidEffect.fields`.

## Tote Boids

- Ein toter Boid sinkt mit `BoidType.sink_speed` senkrecht zum Boden und liegt bis `clear()`. Liegende Tote kosten keine Rechenzeit.
- Abschalten: `FlockSettings.corpses_enabled`.
- Aussehen: `BoidType.dead_texture` und `dead_tint`. Ohne eigenes Bild wird Frame 0 kopfüber gezeichnet (Annahme, nicht abgestimmt).
- Den Boden findet beim Tod einmal der `FloorRay` (`RayCast2D` in `boid_world.tscn`, Maske 1) und zusätzlich jede solide Zone darunter (`floor_below()`). Der höhere Treffer gilt.
- **TileMap:** Die Felsen haben noch keine Physik. Sobald die TileMap aus `feature/tilemap` mit Physik-Layer der Boden ist, die drei Stellen mit `TODO(tilemap)` entfernen (`BoidWorld._floor_below()`, `BoidZone.floor_below()`, `Obstacle.floor_below()`). Ihr Tileset liegt auf Kollisionsebene 1 und passt damit zum `FloorRay`.

## Runde und Statistik

`RoundResult` zählt `rescued`, `died` und `remaining`. Was am Rundenende in `remaining` steht, gilt als „verloren/vergessen“, auch Boids im Netz. Die Ausgabe am Rundenende zeigt alle drei.

## Mut

Jeder Boid hat `courage` zwischen 0 und `BoidType.courage_max`. Der Wert steigt, solange er mindestens `courage_min_neighbours` Nachbarn hat, sonst sinkt er. Lesbar über `group_courage(group)` und `boid.courage` in Zonen. Sichtbar im HUD und im F3-Overlay.

Noch offen und nicht Teil von #49: Mut ausgeben oder angreifen, Effekte, die den Anstieg ändern, Anzeige am einzelnen Boid.

## Bekannte Grenzen

- Ein Schwarzes Loch hinterlässt Tote, die aus dem Kern sinken. Falls das nicht passt: `kill()` bekommt einen Schalter ohne Toten.
- `BoidEffect.Perceiver.HAZARDS` wirkt erst, wenn eine Gefahr (Netz, Schwarzes Loch) ihn an `query_circle()` übergibt.
- Das Netz merkt sich die IDs gestorbener Boids bis zum Levelende (`_caught`). Das ist harmlos, wächst aber.
- Die Layer des Renderers werden nie aussortiert (`LAYER_AABB`). Godot behält sonst das Rechteck vom ersten Zeichnen, und alle Boids verschwinden, sobald die Kamera den Spawn-Bereich verlässt.
