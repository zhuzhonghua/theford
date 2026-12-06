;; maps.scm — map-level data: names only, no coordinates.
;;
;; Scheme owns the *names* of places (anchors, portals) and which NPCs belong
;; to which map. Coordinates, geometry and collision live in Godot
;; (scenes/*.tscn); when Scheme says "go to smithy" Godot resolves that name
;; to a tile. This keeps a single source of truth for the world layout.
;;
;; Each map:
;;   name      display name of the map
;;   zone      "peaceful" | "combat" — drives music / threat rules
;;   music     music track key (resolved by Godot's audio layer)
;;   scene     Godot scene path ("scenes/xxx.tscn") for this map
;;   theme     generated-map look: forest / meadow / dock (floor tile + tree)
;;   anchors   list of semantic location names NPC schedules and quests use
;;   portals   list of tables (id to at label): id, target map id,
;;             "map:anchor" where the player lands, display label
;;   npcs      npc ids that can appear on this map
;;
;; The active map is runtime state (*current-map*); portals only name their
;; target, Godot owns every pixel.
;;
;; Data DSL: `table` (util.scm). Lists keep their order and stay plain lists.

(require "game.util")

(define *maps*
  (table
    (village
      (name = "渡口村")
      (zone = "peaceful")
      (music = "village")
      (scene = "scenes/world.tscn")
      (anchors = '("herb-garden" "apothecary-stand" "mortar-stand" "herb-1" "herb-2" "herb-3" "herb-4" "herb-5" "herb-6"
                   "inn" "inn-yard" "riverbank" "village-square" "board-stand"
                   "smith-home" "apothecary-home" "innkeeper-home" "smithy-door"
                   "river-mud" "rope-end" "winch" "axun-stand" "axun-spot"
                   "ore-1" "ore-2" "ore-3" "grove-gate" "ferry-stele"))
      (portals = (list
                   (table (id = 'to-smithy) (to = 'smithy)
                          (at = "smithy:door") (label = "铁匠铺"))
                   (table (id = 'to-grove) (to = 'grove)
                          (at = "grove:gate-to-village") (label = "雾林小径"))))
      (npcs = '("smith" "apothecary" "innkeeper" "axun")))
    (smithy
      (name = "铁匠铺")
      (zone = "peaceful")
      (music = "village")
      (scene = "scenes/smithy.tscn")
      (anchors = '("door" "forge" "smith-stand" "anvil-stand"))
      (portals = (list
                   (table (id = 'to-village) (to = 'village)
                          (at = "village:smithy-door") (label = "渡口村"))))
      (npcs = '("smith")))
    ;; Procedural map: no authored scene, Godot builds it from game:map-layout.
    ;; The middle corridor is always clear, so entry/center/exit stay connected
    ;; no matter which walls the seed scatters.
    (grove
      (name = "雾林小径")
      (zone = "peaceful")
      (music = "village")
      (scene = "procedural")
      (theme = "forest")
      ;; Generated maps pick up their own short place name for sign headlines;
      ;; the canonical `name` above never changes (HUD/map panel/quests use it).
      (pcg-title = #t)
      (seed = 1337)
      (width = 28)
      (height = 20)
      (sign-text = "林间木牌：雾里有渡船的旧缆绳痕迹，往东能回渡口村。")
      (anchors = '("entry" "center" "watcher" "watcher-near" "sign"
                   "gate-to-village" "gate-to-glade" "ore-1" "ore-2" "ancient-tree"))
      (portals = (list
                   (table (id = 'to-village) (to = 'village) (side = "west")
                          (at = "village:grove-gate") (label = "渡口村"))
                   (table (id = 'to-glade) (to = 'glade) (side = "east")
                          (at = "glade:gate-to-grove") (label = "林间空地"))))
      (npcs = '("forester")))
    ;; Second generated map: a different seed and size, reached through the
    ;; grove's gate. Its only portal returns to the grove's exit anchor.
    (glade
      (name = "林间空地")
      (zone = "peaceful")
      (music = "village")
      (scene = "procedural")
      (theme = "meadow")
      (pcg-title = #t)
      (seed = 2024)
      ;; Room to breathe: the border walls are 64x48 tree sprites, so a 24x16
      ;; clearing looked like a thicket. A bigger floor and fewer inner walls
      ;; keep a real meadow between the path and the hunting grounds.
      (width = 32)
      (height = 20)
      ;; Scatter, don't clump: adjacent single-cell walls would glue into a
      ;; band of 64x48 trees across a clearing this small.
      (walls = 3)
      (trees = 3)
      (wall-gap = #t)
      (sign-text = "空地木牌：雾散时能看到河对岸的集市灯火。")
      ;; Hunting ground: species come from this map row; the layout puts them
      ;; five rows off the corridor. One flier + one tank is the first taste of
      ;; real danger on the way to the old ford. No level/affix here means Lv.1
      ;; with plain species numbers — the gentle first hunting ground.
      (creatures = '((actor/creature/bat 1) (actor/creature/mushroom 1)))
      (anchors = '("entry" "center" "sign" "ore-1" "ore-2" "ancient-tree"
                   "gate-to-grove" "gate-to-oldford"))
      (portals = (list
                   (table (id = 'to-grove) (to = 'grove) (side = "west")
                          (at = "grove:gate-to-glade") (label = "雾林小径"))
                   (table (id = 'to-oldford) (to = 'oldford) (side = "east")
                          (at = "oldford:gate-to-glade") (label = "旧渡口"))))
      (npcs = '()))
    ;; Third generated map: a different seed/size, reached from the glade.
    ;; Its resident is the old ferryman, whose schedule lives on this map;
    ;; everything else (walls, sign, ore, ancient tree) comes from the layout.
    (oldford
      (name = "旧渡口")
      (zone = "peaceful")
      (music = "village")
      (scene = "procedural")
      (theme = "dock")
      (pcg-title = #t)
      (seed = 4242)
      (width = 26)
      (height = 18)
      (sign-text = "旧渡口木牌：上游的旧码头，渡船早就停了。往南回林间空地，往北是废弃的栈桥。")
      (anchors = '("entry" "center" "watcher" "watcher-near" "sign"
                   "gate-to-glade" "gate-to-farshore" "ore-1" "ore-2" "ancient-tree"))
      (portals = (list
                   (table (id = 'to-glade) (to = 'glade) (side = "west")
                          (at = "glade:gate-to-oldford") (label = "林间空地"))
                   ;; A story-gated door: it only opens once the third act's
                   ;; ferry-open fact is written. Before that the player gets a
                   ;; hint instead of a silent no-op at the crossing.
                   (table (id = 'to-farshore) (to = 'farshore) (side = "east")
                          (at = "farshore:gate-to-oldford") (label = "河对岸")
                          (when-fact = '(ford.ferry-open 1))
                          (locked-text = "渡船还没重开，河对岸去不了。"))))
      (npcs = '("ferryman"))
      ;; The endgame ground: two tanks and a flier, spawned far off the path so
      ;; a passer-by is not jumped on the way to the sign. A spec is
      ;; (type count level affix): tougher, richer foes here than in the glade
      ;; so the player's levels and sword have something to push against.
      (creatures = '((actor/creature/mushroom 2 3 tough)
                     (actor/creature/bat 1 2 swift))))
    ;; Fourth generated map: the far shore the entire three-act story is about.
    ;; The oldford crossing opens after the ferry is repaired; everything else
    ;; here is one data row like the other generated maps — theme/seed/size, a
    ;; sign, a resident and a higher-level hunting ground. No scene or engine
    ;; edit is needed to add it.
    (farshore
      (name = "河对岸集市")
      (zone = "peaceful")
      (music = "village")
      (scene = "procedural")
      (theme = "market")
      (pcg-title = #t)
      (seed = 6112)
      (width = 30)
      (height = 20)
      (sign-text = "对岸木牌：渡船一通，集市的货和药铺的供货都能过河了。往西回旧渡口。")
      (anchors = '("entry" "center" "watcher" "watcher-near" "sign"
                   "ancient-tree" "gate-to-oldford" "gate-to-millbank" "ore-1" "ore-2"))
      (portals = (list
                   (table (id = 'to-oldford) (to = 'oldford) (side = "west")
                          (at = "oldford:gate-to-farshore") (label = "旧渡口"))
                   (table (id = 'to-millbank) (to = 'millbank) (side = "east")
                          (at = "millbank:gate-to-farshore") (label = "河湾水磨"))))
      (npcs = '("merchant"))
      (creatures = '((actor/creature/mushroom 2 4 tough)
                     (actor/creature/bat 1 3 swift))))
    ;; S1 content batch: the far shore's hinterland. Each new region is one
    ;; generated-map row (seed/size/theme/sign + resident + spawns), the same
    ;; shape as earlier maps — no scene, engine or Godot change. A portal's `at`
    ;; names the return door's gate anchor, so every landing is beside the door
    ;; that leads back.
    (millbank
      (name = "河湾水磨")
      (zone = "peaceful")
      (music = "village")
      (scene = "procedural")
      (theme = "dock")
      (pcg-title = #t)
      (seed = 8123)
      (width = 30)
      (height = 18)
      (sign-text = "水磨木牌：磨坊挨着旧渡船的水渠，往西回集市，往东是陶窑坡。")
      (anchors = '("entry" "center" "watcher" "watcher-near" "sign"
                   "gate-to-farshore" "gate-to-kiln" "ore-1" "ore-2" "ancient-tree"))
      (portals = (list
                   (table (id = 'to-farshore) (to = 'farshore) (side = "west")
                          (at = "farshore:gate-to-millbank") (label = "河对岸集市"))
                   (table (id = 'to-kiln) (to = 'kiln) (side = "east")
                          (at = "kiln:gate-to-millbank") (label = "陶窑坡"))))
      (npcs = '("miller"))
      (creatures = '((actor/creature/bat 2 4 swift)
                     (actor/creature/mushroom 1 4 tough))))
    (kiln
      (name = "陶窑坡")
      (zone = "peaceful")
      (music = "village")
      (scene = "procedural")
      (theme = "meadow")
      (pcg-title = #t)
      (seed = 9317)
      (width = 28)
      (height = 18)
      (sign-text = "窑场木牌：坡上的陶窑烧了整夜，往西是水磨坊，往东的果园归老顾管。")
      (anchors = '("entry" "center" "watcher" "watcher-near" "sign"
                   "gate-to-millbank" "gate-to-orchard" "ore-1" "ore-2" "ancient-tree"))
      (portals = (list
                   (table (id = 'to-millbank) (to = 'millbank) (side = "west")
                          (at = "millbank:gate-to-kiln") (label = "河湾水磨"))
                   (table (id = 'to-orchard) (to = 'orchard) (side = "east")
                          (at = "orchard:gate-to-kiln") (label = "河湾果园"))))
      (npcs = '("potter"))
      (creatures = '((actor/creature/mushroom 2 5 tough)
                     (actor/creature/bat 1 4 swift))))
    (orchard
      (name = "河湾果园")
      (zone = "peaceful")
      (music = "village")
      (scene = "procedural")
      (theme = "forest")
      (pcg-title = #t)
      (seed = 10513)
      (width = 26)
      (height = 18)
      (sign-text = "果园木牌：河湾的果树结果了，摘完往西走能到陶窑坡。")
      (anchors = '("entry" "center" "watcher" "watcher-near" "sign"
                   "gate-to-kiln" "ore-1" "ore-2" "ancient-tree"))
      (portals = (list
                   (table (id = 'to-kiln) (to = 'kiln) (side = "west")
                          (at = "kiln:gate-to-orchard") (label = "陶窑坡"))))
      (npcs = '("gardener"))
      (creatures = '((actor/creature/bat 2 5 swift)
                     (actor/creature/mushroom 1 5 tough))))))

;; The map the player is currently on. Starts in the village; walking into a
;; portal calls game:enter-portal which flips this and tells Godot where to go.
(define *current-map* 'village)

;; Story-gated doors need facts, but maps.scm must not require story.scm (story
;; already requires maps). The story engine installs a predicate here; a bare
;; data read without the hook treats every door as open.
(define *portal-gate* #f)

;; (map-get id) — the table for a registered map, or #f. `id` is a symbol.
(define (map-get id)
  (table-ref *maps* id))

;; (game:map-name) — display name of the current map, for the always-on HUD
;; label. Godot only knows the id; the displayed name stays in this data row.
(define (game:map-name)
  (let ((m (map-get *current-map*)))
    (if m (table-ref m 'name "") "")))

;; (map-anchors id) — list of anchor names on the map, or '().
(define (map-anchors id)
  (let ((m (map-get id)))
    (if m (table-ref m 'anchors '()) '())))

;; (map-portals id) — list of portal tables on the map, or '().
(define (map-portals id)
  (let ((m (map-get id)))
    (if m (table-ref m 'portals '()) '())))

;; (map-npcs id) — list of npc ids that can appear on this map, or '().
(define (map-npcs id)
  (let ((m (map-get id)))
    (if m (table-ref m 'npcs '()) '())))

;; (map-scene id) — Godot scene path for the map, or #f.
(define (map-scene id)
  (let ((m (map-get id)))
    (if m (table-ref m 'scene #f) #f)))

;; (map-music id) — music key for the map, or #f.
(define (map-music id)
  (let ((m (map-get id)))
    (if m (table-ref m 'music #f) #f)))

;; (map-portal id portal-id) — the portal table on map `id` keyed by its id,
;; or #f. `portal-id` is a symbol.
(define (map-portal id portal-id)
  (let loop ((ps (map-portals id)))
    (cond ((null? ps) #f)
          ((eq? (table-ref (car ps) 'id) portal-id) (car ps))
          (else (loop (cdr ps))))))

;; (game:map-anchors) — anchor names of the *current* map, for the Godot side
;; to verify that every Marker2D it authored has a matching semantic name.
(define (game:map-anchors)
  (map-anchors *current-map*))

;; (game:current-map) — id of the map the player is on (a string).
(define (game:current-map)
  (symbol->string *current-map*))

;; (game:set-current-map id) — keep Scheme's map id in step with Godot when the
;; shell moves the player without walking through a door (acceptance `place` /
;; `goto-map`, save restore). `game:enter-portal` already sets it on a real trip;
;; re-sending the same id there is harmless. Without this, `game:map-name` and
;; `game:enter-portal` keep answering for the old map after a teleport.
(define (game:set-current-map id)
  (set! *current-map* (if (symbol? id) id (string->symbol id)))
  (symbol->string *current-map*))

;; Bridge entry points: Godot passes map ids as strings, convert to the symbols
;; the tables are keyed with (same convention as game:catalog-music).
(define (game:map-scene id) (map-scene (string->symbol id)))
(define (game:map-music id) (map-music (string->symbol id)))

;; (game:enter-portal portal-id) — the player walked into `portal-id` on the
;; current map. Resolve the target, flip *current-map*, and return
;; (target-map target-anchor label). Godot switches the scene and places the
;; player at the target anchor. `portal-id` arrives as a string.
(define (game:enter-portal portal-id)
  (let ((p (map-portal *current-map* (string->symbol portal-id))))
    (if p
        (let* ((gate (table-ref p 'when-fact #f))
               (open? (if (and gate *portal-gate*) (*portal-gate* gate) #t)))
          (if (not open?)
              ;; Godot turns a "locked" reply into a player-visible hint and
              ;; leaves the player on the current map. No state is changed.
              (list "locked" (table-ref p 'locked-text "这条路还不通。"))
              (let ((to (table-ref p 'to))
                    (at (table-ref p 'at ""))
                    (label (table-ref p 'label "")))
                (set! *current-map* to)
                (list (symbol->string to) at label))))
        (begin
          (display "[portal] unknown portal on ")
          (display *current-map*)
          (display ": ")
          (display portal-id)
          (newline)
          '()))))

;; (game:debug-map) — anchors and portal labels for the current map, plus the
;; list of all registered maps, for smoke tests.
(define (game:debug-map)
  (list (cons 'current (symbol->string *current-map*))
        (cons 'anchors (map-anchors *current-map*))
        (cons 'portals (map (lambda (p) (table-ref p 'label))
                            (map-portals *current-map*)))))

;; ---- world overview ---------------------------------------------------------

;; One row per map and one undeduplicated-looking line per actual connection:
;; reciprocal portal declarations collapse into a single undirected edge. The
;; gate predicate is read-only; viewing the map never opens a door or sets facts.
(define (world-map-portal-locked? p)
  (let ((gate (table-ref p 'when-fact #f)))
    (if (and gate *portal-gate*)
        (not (*portal-gate* gate))
        #f)))

(define (world-map-reverse-locked? from to)
  (let loop ((ps (map-portals to)))
    (cond ((null? ps) #f)
          ((and (eq? (table-ref (car ps) 'to) from)
                (world-map-portal-locked? (car ps))) #t)
          (else (loop (cdr ps))))))

(define (world-map-edges)
  (let loop ((entries (hash-table->alist *maps*)) (seen '()) (rows '()))
    (if (null? entries)
        (reverse rows)
        (let ((from (caar entries)))
          (let portals ((ps (map-portals from)) (seen seen) (rows rows))
            (if (null? ps)
                (loop (cdr entries) seen rows)
                (let* ((p (car ps))
                       (to (table-ref p 'to))
                       (forward (list from to))
                       (backward (list to from)))
                  (if (or (member forward seen) (member backward seen))
                      (portals (cdr ps) seen rows)
                      (portals (cdr ps) (cons forward seen)
                        (cons (list (symbol->string from)
                                    (symbol->string to)
                                    (or (world-map-portal-locked? p)
                                        (world-map-reverse-locked? from to)))
                              rows))))))))))

;; (current ((id name) ...) ((from to locked?) ...)). Map order is data order;
;; Godot derives the schematic layout and owns every displayed coordinate.
(define (game:world-map)
  (list (symbol->string *current-map*)
        (map (lambda (entry)
               (list (symbol->string (car entry))
                     (table-ref (cdr entry) 'name "")))
             (hash-table->alist *maps*))
        (world-map-edges)))

;; ---- save slots -------------------------------------------------------------
(register-save-slot! 'map (lambda () *current-map*)
  (lambda (v) (set! *current-map* v)) 'village)
