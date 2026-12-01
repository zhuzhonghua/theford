;;; 方向 3 批 4 验收：多张生成图串成链 + 离图卸载与状态保留。
;;; GM 中输入：load procedural-streaming
;;;
;;; 村庄 → 雾林 → 林间空地 → 回雾林 → 回村庄。离开一张图时场景实例被卸载，
;;; 但布局缓存（KEEP_MAPS）与 Scheme 里的背包 / 已拾取标记都保留：回来时
;;; 地形逐字节一致，捡过的矿石不会重新长出来。

(define (acceptance:steps)
  (list
    (list "note" "批 4：连续穿过两张种子地图，再看回来时状态是否还在" "2.8")
    (list "gm" "speed 0")
    (list "gm" "time 10:00")
    (list "place" "village" "village:riverbank")
    (list "note" "走到村东树林边的入口进雾林，先捡一块矿石做往返凭证" "1.8")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "walk" "ore-1")
    (list "assert-bag" "item/material/ore" "1")
    (list "note" "雾林下方还有一道门通林间空地，走过去按方向键" "2.0")
    (list "walk" "gate-to-glade")
    (list "move" "move_right" "glade")
    (list "assert-map" "glade")
    (list "assert-map-layout" "glade")
    (list "note" "第二张图是另一组种子与尺寸，布局同样可复现" "2.0")
    (list "walk" "center")
    (list "note" "从空地回到雾林：捡过的矿石不该刷新，背包也不该变" "2.0")
    (list "walk" "gate-to-grove")
    (list "move" "move_left" "grove")
    (list "assert-map" "grove")
    (list "assert-bag" "item/material/ore" "1")
    (list "assert-group-count" "ore" "1")
    (list "note" "再回村庄，整条链走完" "1.8")
    (list "walk" "gate-to-village")
    (list "move" "move_left" "village")
    (list "assert-map" "village")
    (list "gm" "speed 1")
    (list "note" "验收完成：多图串联、离图卸载、状态与布局都保留" "2.0")))
