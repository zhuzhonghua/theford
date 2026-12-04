;; creature-levels.scm (data) — the wild creature difficulty curve.
;;
;; One row per creature level: (level hp% atk% xp% extra-drop). Percentages are
;; integers out of 100, so scaling the species row in data/types.scm stays exact
;; and replayable: level 1 is always (100 100 100 0), i.e. the authored numbers.
;; `extra-drop` adds that many items to the species' own drop-count.
;;
;; Affixes are a second, optional multiplier on top of the level row. A map's
;; creature spec names one by symbol (tough / swift / ...); "none" means the
;; plain species. An affix changes the numbers and prefixes the display name,
;; but never decides combat — rules.scm still owns hp/loot/xp.
;;
;; Adding a level or an affix is a data edit: no Godot script, rule or panel.

(define *creature-level-steps*
  '((1 100 100 100 0)
    (2 140 120 150 0)
    (3 180 150 200 1)
    (4 220 180 260 1)
    (5 260 210 320 2)))

(define *creature-affixes*
  (table
    (tough
      (name = "厚甲")
      (hp = 130)
      (atk = 100)
      (xp = 140)
      (drop = 0)
      (speed = 100))
    (swift
      (name = "迅捷")
      (hp = 90)
      (atk = 110)
      (xp = 120)
      (drop = 0)
      (speed = 140))
    (venom
      (name = "剧毒")
      (hp = 100)
      (atk = 250)
      (xp = 150)
      (drop = 0)
      (speed = 100))
    (rich
      (name = "肥硕")
      (hp = 120)
      (atk = 100)
      (xp = 180)
      (drop = 2)
      (speed = 100))))
