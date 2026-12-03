;;; 方向 3 批 2 验收：程序化地图上的实体与装饰。
;;; GM 中输入：load procedural-entities
;;;
;;; 同一 seed 的布局里会长出固定数量的树，一块可 E 阅读的木牌，两处矿石点。
;;; 树进 obstacle 组与实体注册表（可被 A* 绕开、可砍），木牌进 interactable，
;;; 矿石点复用现有 SpawnPoints → 磁吸拾取。全程真人走位。

(define (acceptance:steps)
  (list
    (list "note" "批 2：生成图上按种子摆了 6 棵树、1 块木牌和 2 处矿石" "2.6")
    (list "gm" "speed 0")
    (list "place" "village" "village:riverbank")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    ;; 墙格现在长成树（107 棵），道具再加 6 棵：总数固定来自 seed
    (list "assert-group-count" "obstacle" "107")
    ;; walk-interact 挑的是最近的可互动物，落点旁的矿石会抢在前面，所以先走到牌子边
    (list "note" "先去读木牌：走到牌子旁边按 E，文字来自地图数据不是脚本" "2.0")
    (list "walk" "sign")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "assert-dialog-text" "雾里有渡船的旧缆绳痕迹")
    (list "close-dialog")
    (list "note" "GM 给一把斧头并装备，然后走到树旁按 F 砍第一下" "2.0")
    (list "gm" "give axe 1")
    (list "gm" "equip axe")
    (list "assert-held" "item/tool/axe")
    (list "walk-use")
    (list "assert-last-entity-type" "fixture/tree")
    (list "assert-last-entity-hp" "3")
    (list "note" "再砍一下：树变树桩，两根原木落在脚边被磁吸进包" "2.0")
    (list "use")
    (list "assert-last-entity-type" "fixture/stump")
    (list "assert-bag" "item/material/log" "2")
    (list "note" "走到两处矿石标记，捡起来看背包计数变化" "2.0")
    (list "walk" "ore-1")
    (list "assert-bag" "item/material/ore" "1")
    (list "walk" "ore-2")
    (list "assert-bag" "item/material/ore" "2")
    (list "note" "回村，结束这一批" "1.6")
    (list "walk" "gate-to-village")
    (list "move" "move_left" "village")
    (list "assert-map" "village")
    (list "gm" "speed 1")
    (list "note" "验收完成：生成图上的树、木牌、矿石都接进了原有机制" "2.0")))
