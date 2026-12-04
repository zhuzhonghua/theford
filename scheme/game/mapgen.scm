;; mapgen.scm — deterministic, seed-driven map layouts and props.
;;
;; Scheme owns only generation parameters (seed, size), semantic names and the
;; sign's text; Godot turns the result into a TileMapLayer, Marker2D anchors /
;; portals and real nodes (trees, an interactable sign, ore, NPCs). A layout is
;; a pure function of the map's data row: no runtime state, no global RNG
;; (time.scm's mulberry32 stays reserved for the weather), so a generated map
;; can be dropped and rebuilt byte-identically at any time.
;;
;; A layout is (rows anchors portals props theme):
;;   rows    list of equal-length strings, '.' = floor, '#' = blocked cell
;;   anchors list of (name x y) in tile coordinates
;;   portals list of (id x y) in tile coordinates
;;   props   list of (kind id x y [extra ...]) — tree / sign / ore / npc
;; All of it marshals to GDScript Arrays (lists of strings/numbers).
;;
;; The middle corridor (mid-1 .. mid+1) never gets a wall or a tree, so the
;; entry / centre / exit anchors stay connected for every seed. A door sits on
;; the wall that faces the neighbour it connects (`side` in the portal row, west
;; or east), and every door gets its own approach anchor one tile inside, named
;; after it ("gate-to-glade"). Travel data lands on that anchor, so a trip always
;; puts the player beside the door that leads back.

(require "game.util")
(require "game.time")   ; u32 / imul: 32-bit helpers, no global RNG touched
(require "game.data.maps")
(require "game.data.people")
(require "game.data.catalog")
(require "game.data.types")
(require "game.map-text")

(define *mg-tree-ids*
  '("tree-0" "tree-1" "tree-2" "tree-3" "tree-4" "tree-5"))

;; Small LCG; state is local to each generation, so two calls with the same
;; seed always produce byte-identical rows and props.
(define (mg-next s) (u32 (+ (imul s 1664525) 1013904223)))

(define (mg-fill-row w ch)
  (let loop ((i 0) (acc ""))
    (if (>= i w) acc (loop (+ i 1) (string-append acc ch)))))

(define (mg-set-cell rows x y w ch)
  (let loop ((ys rows) (i 0) (acc '()))
    (if (null? ys)
        (reverse acc)
        (loop (cdr ys) (+ i 1)
              (cons (if (= i y)
                        (string-append (substring (car ys) 0 x) ch
                                       (substring (car ys) (+ x 1) w))
                        (car ys))
                    acc)))))

(define (mg-blank-rows w h)
  (let loop ((y 0) (acc '()))
    (if (>= y h)
        (reverse acc)
        (loop (+ y 1)
              (cons (if (or (= y 0) (= y (- h 1)))
                        (mg-fill-row w "#")
                        (string-append "#" (mg-fill-row (- w 2) ".") "#"))
                    acc)))))

;; A wall candidate must not touch another wall: a random walk of single cells
;; otherwise glues several into a wall of 64x48 tree sprites, which reads as a
;; solid grove and hides whatever spawns behind it.
(define (mg-wall-near? rows x y)
  (let loop ((dy -1) (dx -1))
    (cond ((> dy 1) #f)
          ((> dx 1) (loop (+ dy 1) -1))
          ((and (= dx 0) (= dy 0)) (loop dy (+ dx 1)))
          ((string=? (substring (list-ref rows (+ y dy)) (+ x dx)
                                (+ x dx 1)) "#")
           #t)
          (else (loop dy (+ dx 1))))))

;; Place `count` single-cell walls outside the middle corridor. `gap?` keeps
;; them from touching (a clearing wants scattered clumps, a fog-woods path can
;; stay dense). Returns (rows . final-state) so prop placement continues from
;; the same stream.
(define (mg-carve rows w h mid seed count gap?)
  (let loop ((n 0) (rs rows) (st seed))
    (if (>= n count)
        (cons rs st)
        (let* ((s1 (mg-next st))
               (x (+ 2 (modulo s1 (- w 4))))
               (s2 (mg-next s1))
               (y (+ 1 (modulo s2 (- h 2)))))
          (if (or (= y mid) (= y (- mid 1)) (= y (+ mid 1))
                  (>= x (- w 2))
                  (and gap? (mg-wall-near? rs x y)))
              (loop (+ n 1) rs s2)
              (loop (+ n 1) (mg-set-cell rs x y w "#") s2))))))

(define (mg-open rows x y)
  (and (>= y 0) (< y (length rows))
       (>= x 0) (< x (string-length (list-ref rows y)))
       (equal? (substring (list-ref rows y) x (+ x 1)) ".")))

(define (mg-used? used x y)
  (let loop ((us used))
    (cond ((null? us) #f)
          ((and (= (caar us) x) (= (cdar us) y)) #t)
          (else (loop (cdr us))))))

;; One open cell away from the corridor and from already placed props, or #f.
;; Result: (x y state).
(define (mg-pick-cell rows w h mid st used)
  (let loop ((tries 0) (s st))
    (if (>= tries 60)
        #f
        (let* ((s1 (mg-next s))
               (x (+ 2 (modulo s1 (- w 4))))
               (s2 (mg-next s1))
               (y (+ 1 (modulo s2 (- h 2)))))
          (if (and (mg-open rows x y)
                   (not (or (= y mid) (= y (- mid 1)) (= y (+ mid 1))))
                   (not (mg-used? used x y)))
              (list x y s2)
              (loop (+ tries 1) s2))))))

(define (mg-tree-props rows w h mid st used tree-ids)
  (let loop ((ids tree-ids) (s st) (us used) (acc '()))
    (if (null? ids)
        (cons us (reverse acc))
        (let ((c (mg-pick-cell rows w h mid s us)))
          (if c
              (loop (cdr ids) (caddr c)
                    (cons (cons (car c) (cadr c)) us)
                    (cons (list "tree" (car ids) (car c) (cadr c)) acc))
              (loop (cdr ids) s us acc))))))

;; The sign goes just below the centre of the corridor; fall back to any open
;; off-corridor cell if that exact row is blocked.
(define (mg-sign-pos rows w mid)
  (let loop ((dx 0))
    (if (> dx 2)
        #f
        (let ((x (+ (quotient w 2) dx)))
          (if (mg-open rows x (+ mid 2))
              (list x (+ mid 2))
              (loop (+ dx 1)))))))

(define (mg-props rows w h mid st sign-text reserved tree-ids)
  (let* ((trees (mg-tree-props rows w h mid st reserved tree-ids))
         (used (car trees))
         (base (cdr trees))
         (sign-at (mg-sign-pos rows w mid))
         (s2 (mg-next st))
         (sign-cell (if sign-at sign-at
                        (let ((c (mg-pick-cell rows w h mid s2 used)))
                          (if c (list (car c) (cadr c)) (list 3 (+ mid 2))))))
         (used2 (cons (cons (car sign-cell) (cadr sign-cell)) used))
         (sign (list "sign" "sign" (car sign-cell) (cadr sign-cell) sign-text)))
    (let loop ((n 1) (s s2) (us used2) (acc (cons sign base)))
      (if (> n 2)
          (reverse acc)
          (let ((c (mg-pick-cell rows w h mid s us)))
            (if c
                (loop (+ n 1) (caddr c)
                      (cons (cons (car c) (cadr c)) us)
                      (cons (list "ore" (string-append "ore-" (number->string n))
                                  (car c) (cadr c)) acc))
                (loop (+ n 1) s us acc)))))))

;; Cells already taken by layout props: (kind id x y ...) → (x . y).
(define (mg-prop-cells props)
  (let loop ((ps props) (acc '()))
    (if (null? ps)
        acc
        (let ((p (car ps)))
          (if (and (list? p) (>= (length p) 4))
              (loop (cdr ps) (cons (cons (caddr p) (cadddr p)) acc))
              (loop (cdr ps) acc))))))

;; A wild creature cell: same rules as a prop, plus a minimum row distance from
;; the middle corridor. A spawning ground close to the path would chase every
;; passing villager/player script; five rows out (80px) is further than a
;; creature's sight, so the corridor stays walkable until someone goes hunting.
(define (mg-pick-creature-cell rows w h mid st used)
  (let loop ((r 2))
    (if (< r 0)
        #f
        (or (mg-pick-creature-cell-r rows w h mid st used r)
            (loop (- r 1))))))

;; A spawn clearing. Movement needs a square of radius r; visibility needs one
;; extra row *below* because a tree/wall sprite is 48px tall and anchored at its
;; bottom edge: a tree three rows lower still paints over this cell, while a
;; tree above is merely drawn behind. So the checked box is
;; (x-r .. x+r, y-r .. y+r+1): no wall, tree, ore or NPC may sit there, which
;; also guarantees every wander point around home is walkable.
(define (mg-clear-spawn? rows used x y r)
  (let loop ((dy (- r)) (dx (- r)))
    (cond ((> dy (+ r 1)) #t)
          ((> dx r) (loop (+ dy 1) (- r)))
          (else
           (let ((xx (+ x dx)) (yy (+ y dy)))
             (if (and (mg-open rows xx yy)
                      (not (mg-used? used xx yy)))
                 (loop dy (+ dx 1))
                 #f))))))

;; One pass of the picker with a fixed clearing radius; the wrapper above
;; relaxes the radius if a dense seed leaves no five-by-five gap.
(define (mg-pick-creature-cell-r rows w h mid st used r)
  (let loop ((tries 0) (s st))
    (if (>= tries 200)
        #f
        (let* ((s1 (mg-next s))
               (x (+ 2 (modulo s1 (- w 4))))
               (s2 (mg-next s1))
               (y (+ 1 (modulo s2 (- h 2)))))
          (if (and (mg-open rows x y)
                   (>= (abs (- y mid)) 5)
                   ;; Two cells inside the border: the wall ring is drawn as a
                   ;; band of 64x48 trees, which would otherwise cover the spawn
                   ;; and eat most of its clearing.
                   (>= x 2) (<= x (- w 3))
                   (>= y 2) (<= y (- h 5))
                   (mg-clear-spawn? rows used x y r)
                   (not (mg-used? used x y)))
              (list x y s2)
              (loop (+ tries 1) s2))))))

;; The map row lists species as (type-id count [level] [affix]); each creature
;; becomes a layout prop carrying its type, spritesheet, level and affix, so
;; Godot builds the right body and Scheme scales the numbers at registration.
;; Omitted level/affix mean Lv.1 and "none", i.e. the authored species numbers.
;; Result: (creature id x y type spritesheet-path level affix).
(define (mg-affix-string a)
  (cond ((symbol? a) (symbol->string a))
        ((string? a) a)
        (else "none")))

(define (mg-creature-props m rows w h mid st reserved props)
  (let loop ((specs (table-ref m 'creatures '()))
             (s st)
             (us (append reserved (mg-prop-cells props)))
             (n 0)
             (acc '()))
    (if (null? specs)
        (reverse acc)
        (let* ((spec (car specs))
               (type (car spec))
               (left (cadr spec))
               (level (if (pair? (cddr spec)) (caddr spec) 1))
               (affix (if (pair? (cddr spec))
                          (if (pair? (cdddr spec)) (cadddr spec) 'none)
                          'none))
               (key (string->symbol (type-field type 'sprite "creature:slime")))
               (sprite (catalog-creature key)))
          (if (or (not (number? left)) (<= left 0) (not sprite))
              (loop (cdr specs) s us n acc)
              (let ((c (mg-pick-creature-cell rows w h mid s us)))
                (if c
                    (loop (cons (list type (- left 1) level affix) (cdr specs))
                          (caddr c)
                          (cons (cons (car c) (cadr c)) us)
                          (+ n 1)
                          (cons (list "creature"
                                      (string-append "creature-" (number->string (+ n 1)))
                                      (car c) (cadr c)
                                      (symbol->string type)
                                      sprite
                                      level
                                      (mg-affix-string affix))
                                acc))
                    (loop (cdr specs) s us n acc))))))))

;; NPCs named by the map's data row travel with the layout, so Godot can build
;; them synchronously (no RPC round trip) before the player can walk in.
;; Result: (id x y display spritesheet-path).

(define (mg-npc-props m rows w h mid st reserved)
  (let loop ((ids (table-ref m 'npcs '())) (s st) (acc '()))
    (if (null? ids)
        (reverse acc)
        (let* ((id (car ids))
               (sym (string->symbol id))
               (person (table-ref *people* sym (table)))
               (display (table-ref person 'display id))
               (sheet (catalog-character sym 'spritesheet))
               (c (mg-pick-cell rows w h mid s reserved)))
          (if c
              (loop (cdr ids) (caddr c)
                    (cons (list "npc" id (car c) (cadr c) display
                                (if sheet sheet ""))
                          acc))
              (loop (cdr ids) s acc))))))

;; Portal cells are assigned by declaration order: (w-3, mid) for the first,
;; (w-3, mid+3) for the second, then (2, mid+3) ... Their approach anchors sit
;; one cell to the left, so walking never ends on a portal cell.
;; One ancient tree per generated map, at a fixed off-corridor cell when open.
;; It is the real-world "undefined event" target on new maps: no authored rule.
(define (mg-ancient-prop rows w h mid st reserved)
  (let* ((x (+ 4 (quotient w 4)))
         (y (+ mid 4))
         (c (if (mg-open rows x y)
                (list x y st)
                (mg-pick-cell rows w h mid st reserved))))
    (if c
        (list "ancient-tree" "ancient-tree" (car c) (cadr c))
        '())))

;; Door cells come from data, not from declaration order: a portal row declares
;; the wall it faces (`side` = "west" | "east"), and two doors on the same wall
;; stack downwards by 3 tiles so they never share the corridor's row.
(define (mg-door-cells portals w mid)
  (let loop ((ps portals) (west 0) (east 0) (acc '()))
    (if (null? ps)
        (reverse acc)
        (let* ((p (car ps))
               (side (table-ref p 'side "east"))
               (k (if (string=? side "west") west east))
               (y (+ mid (* 3 k)))
               (x (if (string=? side "west") 2 (- w 3))))
          (loop (cdr ps)
                (if (string=? side "west") (+ west 1) west)
                (if (string=? side "west") east (+ east 1))
                (cons (list side x y) acc))))))

;; The approach cell of a door: one tile inside the map.
(define (mg-gate-cell door)
  (list (if (string=? (car door) "west") (+ (cadr door) 1) (- (cadr door) 1))
        (caddr door)))

(define (mg-door-anchor-cells doors)
  (map mg-gate-cell doors))

(define (mg-gate-anchors portals doors)
  (let loop ((ps portals) (ds doors) (acc '()))
    (if (null? ps)
        (reverse acc)
        (let* ((id (symbol->string (table-ref (car ps) 'id "")))
               (g (mg-gate-cell (car ds))))
          (loop (cdr ps) (cdr ds)
                (cons (list (string-append "gate-" id) (car g) (cadr g)) acc))))))

(define (mg-clear-cells rows cells w)
  (if (null? cells)
      rows
      (mg-clear-cells (mg-set-cell rows (caar cells) (cadar cells) w ".")
                      (cdr cells) w)))

(define (mg-pair-cells cells)
  (map (lambda (c) (cons (car c) (cadr c))) cells))

;; Props carry their own cells, so a semantic anchor for the sign is taken
;; from the generated prop instead of recomputing the fallback placement.
(define (mg-named-prop props kind)
  (let loop ((ps props))
    (cond ((null? ps) #f)
          ((string=? (car (car ps)) kind) (car ps))
          (else (loop (cdr ps))))))

;; Portal rows carry the door's side as a fourth field: Godot rotates the hint
;; arrow with it, so an east/west gate points out of the map instead of down
;; like the authored village doors. The cell still comes from `doors`, so the
;; arrow and the walkable trigger are the same tile by construction.
(define (mg-portal-rows portals doors)
  (let loop ((ps portals) (ds doors) (acc '()))
    (if (null? ps)
        (reverse acc)
        (loop (cdr ps) (cdr ds)
              (cons (list (symbol->string (table-ref (car ps) 'id ""))
                          (cadr (car ds)) (caddr (car ds)) (car (car ds)))
                    acc)))))

(define (mapgen-layout id)
  (let* ((m (map-get id))
         (seed (table-ref m 'seed 1))
         (w (table-ref m 'width 28))
         (h (table-ref m 'height 20))
         (mid (quotient h 2))
         (center-x (quotient w 2))
         (portals (map-portals id))
         ;; Density is per map: a clearing stays open, a wooded path is dense.
         ;; Defaults keep older maps byte-identical.
         (wall-count (table-ref m 'walls 12))
         (tree-count (table-ref m 'trees 6))
         (tree-ids (take-n *mg-tree-ids* tree-count))
         ;; Doors sit on the wall their `side` names; `entry` is the west-side
         ;; resting spot two rows below the corridor, so a villager sleeping
         ;; there never stands on (or blocks) a door.
         (doors (mg-door-cells portals w mid))
         (door-cells (map (lambda (d) (list (cadr d) (caddr d))) doors))
         (gate-cells (mg-door-anchor-cells doors))
         (entry-cell (list 2 (+ mid 2)))
         (watch-cell (list center-x (- mid 2)))
         (reserved (mg-pair-cells (append (list watch-cell entry-cell)
                                         door-cells gate-cells)))
         (wall-gap (table-ref m 'wall-gap #f))
         (carved (mg-carve (mg-blank-rows w h) w h mid seed wall-count wall-gap))
         ;; Reserved cells are cleared and never given a wall, tree or ore.
         (rows (mg-clear-cells (car carved)
                               (append (list watch-cell entry-cell)
                                       door-cells gate-cells) w))
         (sign-text (table-ref m 'sign-text "林间木牌：雾里有渡船的旧缆绳痕迹。"))
         (ancient (mg-ancient-prop rows w h mid (cdr carved) reserved))
         (props (append (mg-props rows w h mid (cdr carved) sign-text reserved tree-ids)
                        (mg-npc-props m rows w h mid (cdr carved) reserved)
                        (if (null? ancient) '() (list ancient))))
         ;; Creatures come last, so they never take a cell a sign, tree, ore or
         ;; NPC already owns; their spawns stay five rows off the corridor.
         (props (append props
                        (mg-creature-props m rows w h mid (cdr carved) reserved props)))
         (npc-anchors (if (null? (table-ref m 'npcs '()))
                          '()
                          (list (list "watcher" center-x (- mid 2))
                                (list "watcher-near" center-x (- mid 1)))))
         ;; Quests and scripts address the sign by name, never by a seed-dependent
         ;; cell: the anchor points at whatever cell the sign generator picked.
         (sign-prop (mg-named-prop props "sign"))
         (sign-anchors (if sign-prop
                           (list (list "sign" (caddr sign-prop) (cadddr sign-prop)))
                           '()))
         (ancient-anchors (if (null? ancient)
                              '()
                              (list (list "ancient-tree" (caddr ancient) (cadddr ancient))))))
    (list rows
          (append (list (list "entry" (car entry-cell) (cadr entry-cell))
                        (list "center" center-x mid))
                  npc-anchors
                  sign-anchors
                  ancient-anchors
                  (mg-gate-anchors portals doors))
          (mg-portal-rows portals doors)
          props
          (table-ref m 'theme "forest"))))

;; Bridge entry: ids arrive from GDScript as strings. Generated maps may ask
;; the model for their short place name here, while the map switch is still
;; behind its cover. Reading a sign later is then a pure cache hit — E must
;; open the narrator immediately, not wait for an inference.
(define (game:map-layout id)
  (let ((mid (if (symbol? id) id (string->symbol id))))
    (map-title:for mid)
    (mapgen-layout mid)))
