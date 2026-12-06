;;; 方向 3 内容批 6 验收：村里最短的一条支线（阿笋的小忙）。
;;; GM 中输入：load axun-nails
;;;
;;; 这条刻意是"最省事"的铺量：只往 data/quests.scm 加一行任务数据，
;;; 复用已有的铁矿石掉落点与阿笋的日程锚点，不新增地图/实体/代码。
;;; 全程真实走位与 E / 话题交互；矿石捡拾在 bag-pickup 已覆盖，这里 GM
;;; 注入直奔交差判定。验完在 J 任务日志里能看到新增的这一行。

(define (acceptance:steps)
  (list
    (list "note" "内容批 6：新支线只加数据；J 任务日志会多列出一条可查看的支线" "2.6")
    (list "gm" "speed 0")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")
    (list "assert-quest" "axun-nails" "not-offered")
    (list "assert-xp" "0")

    (list "note" "08:00 阿笋按日程站在村口，走到他旁边按 E 接任务" "2.4")
    (list "assert-npc" "axun" "axun-stand")
    (list "walk" "axun-spot")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "topic" "quest")
    (list "assert-quest" "axun-nails" "accepted")
    (list "assert-quest-progress" "axun-nails" "0" "0" "2")
    (list "close-dialog")

    (list "note" "注入两块矿石后回去交差：xp 与干粮入包" "2.4")
    (list "gm" "give ore 2")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "topic" "give")
    (list "assert-quest" "axun-nails" "completed")
    (list "assert-quest-progress" "axun-nails" "0" "2" "2")
    (list "assert-xp" "25")
    (list "assert-bag" "item/food/meat" "1")
    (list "close-dialog")

    (list "note" "J 任务日志里这条支线显示已完成，证明新内容在游戏里能查看" "2.4")
    (list "press" "J")
    (list "assert-quest-panel" "open")
    (list "assert-quest-panel-state" "axun-nails" "completed")
    (list "assert-quest-panel-text" "axun-nails" "完成")
    (list "press" "J")

    (list "note" "午间与傍晚：阿笋和陈婆在村的日程锚点必须错开，不会画在一个人身上" "2.6")
    (list "gm" "time 11:30")
    (list "sync-people")
    (list "assert-npc-plan" "apothecary" "village:inn-yard")
    (list "assert-npc-plan" "axun" "village:board-stand")
    (list "gm" "time 18:30")
    (list "sync-people")
    (list "assert-npc-plan" "apothecary" "village:village-square")
    (list "assert-npc-plan" "axun" "village:ferry-stele")

    (list "gm" "speed 1")
    (list "note" "验收完成：加数据就多一条可接、可做、可交、可查看的支线" "2.0")))
