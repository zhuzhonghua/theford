;;; 方向 3 地图批：第三张程序化地图「旧渡口」。
;;; GM 中输入：load oldford
;;;
;;; 村庄 → 雾林 → 林间空地 → 旧渡口 → 原路回村，全程真实走位与过门。
;;; 新地图只加数据（seed/尺寸/锚点/门/木牌文案 + 一位住民），地形由 mapgen
;;; 生成；同时断言布局可复现、老渡工按日程就位、木牌能读、往返状态不丢。

(define (acceptance:steps)
  (list
    (list "note" "地图批：先穿过两道熟悉的门，再从林间空地走新开的门去旧渡口" "2.8")
    (list "gm" "speed 0")
    (list "gm" "time 10:00")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")
    (list "wait" "0.3")
    (list "assert-map-name" "渡口村")

    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "wait" "0.3")
    (list "assert-map-name" "雾林小径")
    (list "assert-map-theme" "grove" "forest" "11" "12")
    ;; 进雾林从村门进来，落点就在回村那道门旁边
    (list "assert-near" "gate-to-village")
    (list "walk" "gate-to-glade")
    (list "move" "move_right" "glade")
    (list "assert-map" "glade")
    (list "wait" "0.3")
    (list "assert-map-name" "林间空地")
    (list "assert-map-layout" "glade")
    (list "assert-map-theme" "glade" "meadow" "2" "12")
    ;; 门箭头必须画在触发格上并朝地图外，否则玩家追着箭头走却过不了门。
    (list "assert-portal-hint" "to-oldford" "east")
    (list "assert-near" "gate-to-grove")

    (list "note" "林间空地东边的门通旧渡口：走 gate-to-oldford 按方向键过去" "2.2")
    (list "walk" "gate-to-oldford")
    (list "move" "move_right" "oldford")
    (list "assert-map" "oldford")
    (list "wait" "0.3")
    (list "assert-map-name" "旧渡口")
    (list "assert-near" "gate-to-glade")
    (list "assert-map-layout" "oldford")
    ;; 第 6~9 个参数是墙树帧 x y w h：旧渡口用单棵枯树（32px，两层），
    ;; 不是 (0,80) 那丛三层的灌木。
    (list "assert-map-theme" "oldford" "dock" "12" "15" "64" "0" "32" "32")

    (list "note" "10:00 老渡工按日程站在 watcher；这张图的墙、木牌、矿石都由 seed 4242 生成" "2.4")
    (list "assert-npc" "ferryman" "watcher")
    (list "walk" "center")
    (list "assert-near" "center")

    (list "note" "走到木牌前按 E 读：新地图的内容文本走同一套规则，不是硬编码" "2.2")
    (list "walk-interact")
    (list "assert-dialog" "open")
    (list "assert-dialog-text" "旧渡口木牌")
    (list "close-dialog")

    (list "note" "回程：每张图的落点都在回程门旁边，按原路一趟趟走回去" "2.2")
    (list "walk" "gate-to-glade")
    (list "move" "move_left" "glade")
    (list "assert-map" "glade")
    (list "assert-near" "gate-to-oldford")
    (list "walk" "gate-to-grove")
    (list "move" "move_left" "grove")
    (list "assert-map" "grove")
    (list "assert-near" "gate-to-glade")
    (list "walk" "gate-to-village")
    (list "move" "move_left" "village")
    (list "assert-map" "village")

    (list "gm" "speed 1")
    (list "note" "验收完成：新增地图可进、可走、有住民、木牌可读、往返状态保留" "2.0")))
