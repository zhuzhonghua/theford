;; mapgen.scm — deterministic, seed-driven map layouts and props.
;;
;; Scheme owns only generation parameters (seed, size), semantic names and the
;; sign's text; Godot turns the result into a TileMapLayer, Marker2D anchors /
;; portals and real nodes (tree sprites, an interactable sign, ore spawn marks).
;; The layout is a pure function of the map's data row: no runtime state, no
;; global RNG (time.scm's mulberry32 state stays reserved for the weather).
;;
;; A layout is (rows anchors portals props):
;;   rows    list of equal-length strings, '.' = floor, '#' = blocked cell
;;   anchors list of (name x y) in tile coordinates
;;   portals list of (id x y) in tile coordinates
;;   props   list of (kind id x y [text]) — kind: "tree" | "sign" | "ore"
;; All of it marshals to GDScript Arrays (lists of strings/numbers).
;;
;; The middle corridor (mid-1 .. mid+1) is never given a wall or a tree, so
;; entry / center / exit / portal stay connected for every seed. Anchors must
;; never sit on a portal cell: standing there auto-travels on the next frame.

(require "game.util")
(require "game.time")   ; u32 / imul: 32-bit helpers, no global RNG touched
(require "game.data.maps")
(require "game.data.people")
(require "game.data.catalog")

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

;; Place `count` single-cell walls outside the middle corridor. Returns
;; (rows . final-state) so prop placement continues from the same stream.
(define (mg-carve rows w h mid seed count)
  (let loop ((n 0) (rs rows) (st seed))
    (if (>= n count)
        (cons rs st)
        (let* ((s1 (mg-next st))
               (x (+ 2 (modulo s1 (- w 4))))
               (s2 (mg-next s1))
               (y (+ 1 (modulo s2 (- h 2)))))
          (if (or (= y mid) (= y (- mid 1)) (= y (+ mid 1))
                  (>= x (- w 2)))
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

(define (mg-tree-props rows w h mid st used)
  (let loop ((ids *mg-tree-ids*) (s st) (us used) (acc '()))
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

(define (mg-props rows w h mid st sign-text)
  (let* ((trees (mg-tree-props rows w h mid st
                               (list (cons (quotient w 2) (- mid 2)))))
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

;; NPCs named by the map's data row travel with the layout, so Godot can build
;; them synchronously (no RPC round trip) before the player can walk in.
;; Result: (id x y display spritesheet-path).
(define (mg-npc-props m rows w h mid st)
  (let loop ((ids (table-ref m 'npcs '())) (s st) (acc '()))
    (if (null? ids)
        (reverse acc)
        (let* ((id (car ids))
               (sym (string->symbol id))
               (person (table-ref *people* sym (table)))
               (display (table-ref person 'display id))
               (sheet (catalog-character sym 'spritesheet))
               (c (mg-pick-cell rows w h mid s
                                (list (cons (quotient w 2) (- mid 2))))))
          (if c
              (loop (cdr ids) (caddr c)
                    (cons (list "npc" id (car c) (cadr c) display
                                (if sheet sheet ""))
                          acc))
              (loop (cdr ids) s acc))))))

(define (mapgen-layout id)
  (let* ((m (map-get id))
         (seed (table-ref m 'seed 1))
         (w (table-ref m 'width 28))
         (h (table-ref m 'height 20))
         (mid (quotient h 2))
         (entry-x 2)
         (portal-x (- w 3))
         (exit-x (- portal-x 1))
         (center-x (quotient w 2))
         (carved (mg-carve (mg-blank-rows w h) w h mid seed 12))
         ;; The watcher cell is reserved for the NPC: clear any wall that the
         ;; seed happened to drop there, and keep props away from it.
         (rows (mg-set-cell (car carved) center-x (- mid 2) w "."))
         (sign-text (table-ref m 'sign-text "林间木牌：雾里有渡船的旧缆绳痕迹。"))
         (props (append (mg-props rows w h mid (cdr carved) sign-text)
                        (mg-npc-props m rows w h mid (cdr carved)))))
    ;; The exit anchor sits BEFORE the portal cell: standing on a portal
    ;; auto-travels on the next frame, so an anchor must never share that cell.
    (list rows
          (list (list "entry" entry-x mid)
                (list "center" center-x mid)
                (list "exit" exit-x mid)
                (list "watcher" center-x (- mid 2))
                (list "watcher-near" center-x (- mid 1)))
          (list (list "to-village" portal-x mid))
          props)))

;; Bridge entry: ids arrive from GDScript as strings.
(define (game:map-layout id)
  (mapgen-layout (if (symbol? id) id (string->symbol id))))
