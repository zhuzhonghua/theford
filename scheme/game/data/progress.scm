;; progress.scm (data) — the player's growth curve.
;;
;; One row per level: (level xp-needed-at-this-level max-hp power-bonus).
;; Experience comes from quest rewards; `progress.scm` turns the shared xp
;; counter into a level and reads the rest of the row. Adding a level or
;; stretching the curve is a data edit — no code, panel or rule changes.
;;
;; Rows must be sorted by `at`; the first row is level 1 at 0 xp.
;; The authored content currently offers ~200 xp (six quest chains), so the
;; curve reaches level 4 inside the story and level 5 is headroom for the next
;; content batches.

(define *level-steps*
  '((1   0 10 0)
    (2  40 12 1)
    (3 100 14 2)
    (4 180 16 3)
    (5 280 18 4)))
