;; mapgen.scm — deterministic, seed-driven map layouts.
;;
;; Scheme owns only generation parameters (seed, size) and semantic names;
;; Godot turns the result into a TileMapLayer, Marker2D anchors and portals.
;; The layout is a pure function of the map's data row: no runtime state, no
;; global RNG (time.scm's mulberry32 state must stay reserved for the weather).
;;
;; A layout is (rows anchors portals):
;;   rows    list of equal-length strings, '.' = floor, '#' = blocked cell
;;   anchors list of (name x y) in tile coordinates
;;   portals list of (id x y) in tile coordinates
;; All three marshal to GDScript Arrays (lists of strings/numbers).
;;
;; Generation keeps the middle corridor clear so entry/center/exit are always
;; connected; only scattered single-cell walls elsewhere vary with the seed.

(require "game.util")
(require "game.time")   ; u32 / imul: 32-bit helpers, no global RNG touched
(require "game.data.maps")

;; Small LCG; state is local to each generation, so two calls with the same
;; seed always produce byte-identical rows.
(define (mg-next s) (u32 (+ (imul s 1664525) 1013904223)))

(define (mg-fill-row w ch)
  (let loop ((i 0) (acc ""))
    (if (>= i w) acc (loop (+ i 1) (string-append acc ch)))))

(define (mg-set-cell rows x y w)
  (let loop ((ys rows) (i 0) (acc '()))
    (if (null? ys)
        (reverse acc)
        (loop (cdr ys) (+ i 1)
              (cons (if (= i y)
                        (string-append (substring (car ys) 0 x) "#"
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

;; Place `count` single-cell walls outside the middle corridor. Skipping
;; mid-1/mid/mid+1 is what guarantees a walkable route between all anchors.
(define (mg-carve rows w h mid seed count)
  (let loop ((n 0) (rs rows) (st seed))
    (if (>= n count)
        rs
        (let* ((s1 (mg-next st))
               (x (+ 2 (modulo s1 (- w 4))))
               (s2 (mg-next s1))
               (y (+ 1 (modulo s2 (- h 2)))))
          (if (or (= y mid) (= y (- mid 1)) (= y (+ mid 1))
                  (>= x (- w 2)))
              (loop (+ n 1) rs s2)
              (loop (+ n 1) (mg-set-cell rs x y w) s2))))))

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
         (rows (mg-carve (mg-blank-rows w h) w h mid seed 12)))
    ;; The exit anchor sits BEFORE the portal cell: standing on a portal
    ;; auto-travels on the next frame, so an anchor must never share that cell.
    (list rows
          (list (list "entry" entry-x mid)
                (list "center" center-x mid)
                (list "exit" exit-x mid))
          (list (list "to-village" portal-x mid)))))

;; Bridge entry: ids arrive from GDScript as strings.
(define (game:map-layout id)
  (mapgen-layout (if (symbol? id) id (string->symbol id))))
