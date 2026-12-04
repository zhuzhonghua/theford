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
                   "inn" "inn-yard" "riverbank" "village-square"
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
      (seed = 4242)
      (width = 26)
      (height = 18)
      (sign-text = "旧渡口木牌：上游的旧码头，渡船早就停了。往南回林间空地，往北是废弃的栈桥。")
      (anchors = '("entry" "center" "watcher" "watcher-near" "sign"
                   "gate-to-glade" "ore-1" "ore-2" "ancient-tree"))
      (portals = (list
                   (table (id = 'to-glade) (to = 'glade) (side = "west")
                          (at = "glade:gate-to-oldford") (label = "林间空地"))))
      (npcs = '("ferryman"))
      ;; The endgame ground: two tanks and a flier, spawned far off the path so
      ;; a passer-by is not jumped on the way to the sign. A spec is
      ;; (type count level affix): tougher, richer foes here than in the glade
      ;; so the player's levels and sword have something to push against.
      (creatures = '((actor/creature/mushroom 2 3 tough)
                     (actor/creature/bat 1 2 swift))))))

;; The map the player is currently on. Starts in the village; walking into a
;; portal calls game:enter-portal which flips this and tells Godot where to go.
(define *current-map* 'village)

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
        (let ((to (table-ref p 'to))
              (at (table-ref p 'at ""))
              (label (table-ref p 'label "")))
          (set! *current-map* to)
          (list (symbol->string to) at label))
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

;; ---- save slots -------------------------------------------------------------
(register-save-slot! 'map (lambda () *current-map*)
  (lambda (v) (set! *current-map* v)) 'village)
