;;; 方向 3 内容批 5 验收：程序化地图上的第一条支线任务。
;;; GM 中输入：load forester-traces
;;;
;;; 把新铺的内容串起来：雾林小径的守林人给出任务，玩家按 E 问话、
;;; 走到生成图里的木牌前按 E 查看、捡两块矿石交差。目标 id 用
;;; mapgen 给出的稳定名字（grove:sign），不靠种子算出的坐标。
;;; 全程真实走位与过门；矿石捡拾在 bag-pickup 已覆盖，这里 GM 注入直奔判定。

(define (acceptance:steps)
  (list
    (list "note" "内容批 5：新支线把生成图、守林人和林间木牌接进任务循环；先暂停时间让守林人站定" "2.6")
    (list "gm" "speed 0")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")
    (list "assert-quest" "forester-traces" "not-offered")
    (list "assert-xp" "0")

    (list "note" "从河滩沿村道走到村东入口，再按方向键走进雾林小径" "2.4")
    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "assert-npc" "forester" "watcher")
    (list "walk" "watcher-near")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "topic" "quest")
    (list "assert-quest" "forester-traces" "accepted")
    (list "assert-quest-progress" "forester-traces" "0" "0" "1")
    (list "note" "再问一次，talk 目标推进到看木牌阶段" "2.4")
    (list "topic" "quest")
    (list "assert-quest-progress" "forester-traces" "0" "1" "1")
    (list "assert-quest-progress" "forester-traces" "1" "0" "1")
    (list "close-dialog")

    (list "note" "走到林间木牌前按 E：生成图上的实体用稳定的 grove:sign 名字被任务认出" "2.4")
    (list "walk" "sign")
    (list "assert-near" "sign")
    (list "press" "E")
    (list "assert-quest-progress" "forester-traces" "1" "1" "1")
    (list "assert-quest-progress" "forester-traces" "2" "0" "2")
    (list "close-dialog")

    (list "note" "注入两块矿石后回去交差：xp 与干粮奖励入包" "2.4")
    (list "gm" "give ore 2")
    (list "walk" "watcher-near")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "topic" "give")
    (list "assert-quest" "forester-traces" "completed")
    (list "assert-quest-progress" "forester-traces" "2" "2" "2")
    (list "assert-xp" "35")
    (list "assert-bag" "item/food/meat" "1")
    (list "close-dialog")

    (list "note" "J 任务日志里这条支线显示已完成" "2.4")
    (list "press" "J")
    (list "assert-quest-panel" "open")
    (list "assert-quest-panel-state" "forester-traces" "completed")
    (list "assert-quest-panel-text" "forester-traces" "完成")
    (list "press" "J")

    (list "note" "原路走出雾林回村，支线不影响主线与过图" "2.4")
    (list "walk" "gate-to-village")
    (list "move" "move_left" "village")
    (list "assert-map" "village")
    (list "gm" "speed 1")
    (list "note" "验收完成：程序化地图上的支线可接、可做、可交、可记入日志" "2.0")))
