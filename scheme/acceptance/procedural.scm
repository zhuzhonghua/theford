;;; 方向 3 批 1 验收：程序化地图骨架。
;;; GM 中输入：load procedural
;;;
;;; 从河滩走到新入口，按方向键过门，在同一 seed 生成的地图上走过走廊、
;;; 确认布局可复现，再原路回到村庄。全程用真实走位与过门，不靠瞬移。

(define (acceptance:steps)
  (list
    (list "note" "批 1：程序化地图。先在河滩确认新入口，再走进去看种子生成的地形" "2.6")
    (list "gm" "speed 0")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")
    (list "assert-map-layout" "grove")
    (list "note" "沿村道走到东侧树林边的雾林入口，再按方向键过门" "1.8")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "assert-near" "gate-to-village")
    (list "note" "这张图由 seed 1337 生成：中间走廊永远通，墙按种子散落" "2.0")
    (list "walk" "center")
    (list "assert-near" "center")
    (list "note" "走回进来那道门旁边，再按方向键回渡口村" "1.8")
    (list "walk" "gate-to-village")
    (list "assert-near" "gate-to-village")
    (list "move" "move_left" "village")
    (list "assert-map" "village")
    (list "gm" "speed 1")
    (list "note" "验收完成：程序化地图可进、可走、布局可复现" "2.0")))
