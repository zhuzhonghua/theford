;; map-text.scm — data for procedural map titles (pure data).
;;
;; A generated map already gets its layout from a seed, but its name and the
;; sign's prose are still authored one row at a time. This file holds the
;; prompt pieces used to give each seed its own short place name, so a new
;; generated map needs no new copywriting. Author names stay the canonical
;; HUD/map-panel labels: the generated title is only used where a player
;; reads a sign on that map (panel headline and the narrator's prompt).
;;
;; Place names are narrative only. They never enter quest targets, story
;; facts, portals or NPC schedules.

(define *map-title-sys*
  "你在给《渡口》的地图题名。只输出一个 2 到 4 个汉字的中文地名，不要标点、引号、解释或前后缀，不要重复地图本名。")

(define *map-title-template*
  "<|im_start|>system\n{sys}<|im_end|>\n<|im_start|>user\n地图本名：{name}\n环境：{theme}\n作者题记：{author}\n请给这个地方另起一个短地名。<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>")

;; Known themes get a player-facing word; an unknown theme falls back to its
;; raw id, the same convention as the weather/activity label tables.
(define *map-theme-labels*
  (table
    (forest = "雾林")
    (meadow = "草甸")
    (dock = "渡口")
    (market = "集市")))
