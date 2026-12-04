;;; 方向 3 对岸批验收：故事门槛的渡船 + 河对岸集市 + 货郎支线。
;;; GM 中输入：load farshore
;;;
;;; 三幕结局说"信送到了对岸"，此前对岸只是一句旁白。这条脚本按真实玩法
;;; 走进这条新内容：先走到旧渡口的东门，验证渡船没修好时过不去；手动放完
;;; 第三幕 beat 后过河，断言新图的名字/主题/布局/住民/木牌；再接货郎的
;;; 药草订单（talk → count），回村采药交差，xp 与奖励入包。

(define (acceptance:steps)
  (list
    (list "note" "对岸批：从河滩一路走到旧渡口，先试还没开的渡船" "2.8")
    ;; 旧会话里可能已经有 ferry 的 fact，先重开一局保证"未解锁"可断言。
    (list "gm" "restart")
    ;; 日志计数断言只看本轮：同窗口重复 load 时，旧回放的提示不能混进来。
    (list "clear-log")
    (list "gm" "speed 0")
    (list "gm" "time 10:00")
    (list "place" "village" "village:riverbank")
    (list "assert-map" "village")

    (list "walk" "grove-gate")
    (list "move" "move_right" "grove")
    (list "assert-map" "grove")
    (list "walk" "gate-to-glade")
    (list "move" "move_right" "glade")
    (list "assert-map" "glade")
    (list "walk" "gate-to-oldford")
    (list "move" "move_right" "oldford")
    (list "assert-map" "oldford")
    (list "assert-map-name" "旧渡口")

    (list "note" "东边的门通往对岸；渡船没重开时按方向键只会得到提示，人留在旧渡口" "2.6")
    (list "walk" "gate-to-farshore")
    (list "key" "move_right" "0.7")
    (list "assert-map" "oldford")
    (list "assert-log" "渡船还没重开")
    ;; 回归：拒绝过门后玩家仍站在门格上。松键后若立刻重入，会一遍遍盖黑幕、
    ;; 刷同一句提示，画面看起来就是"一闪一闪"。等几个帧确认只提示一次。
    (list "wait" "0.6")
    (list "assert-log-count" "渡船还没重开" "1")

    (list "note" "正常玩法是走完三幕任务链；这里手动放第三幕 beat 取得 ford.ferry-open" "2.6")
    (list "story-beat" "ferry-open")
    (list "assert-story-fact" "ford.ferry-open" "1")
    (list "assert-story-line" "我爹留下的")
    (list "story-skip")

    (list "note" "渡船开了，同一道门现在真的能过河" "2.2")
    (list "walk" "gate-to-farshore")
    (list "move" "move_right" "farshore")
    (list "assert-map" "farshore")
    (list "wait" "0.3")
    (list "assert-map-name" "河对岸集市")
    (list "assert-map-theme" "farshore" "market" "12" "15")
    (list "assert-map-layout" "farshore")
    (list "assert-near" "gate-to-oldford")

    (list "note" "10:00 货郎按日程站在集市的摊位上；木牌和矿石都由种子生成" "2.4")
    (list "assert-npc" "merchant" "watcher")
    (list "walk" "sign")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "assert-dialog-text" "对岸木牌")
    (list "close-dialog")

    (list "note" "找货郎接订单：先问清要什么，任务日志会多一条新支线" "2.4")
    (list "assert-quest" "market-supply" "not-offered")
    (list "walk" "watcher-near")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "topic" "quest")
    (list "assert-quest" "market-supply" "accepted")
    (list "assert-quest-progress" "market-supply" "0" "0" "1")
    (list "assert-quest-progress" "market-supply" "1" "0" "3")
    (list "close-dialog")

    (list "note" "草药要回渡口村陈婆的药圃采；这里像玩家一样采好后回来交差" "2.6")
    (list "gm" "give herb 3")
    (list "press" "E")
    (list "assert-dialog" "open")
    (list "topic" "quest")
    (list "assert-quest-progress" "market-supply" "0" "1" "1")
    (list "assert-quest-progress" "market-supply" "1" "0" "3")
    (list "topic" "give")
    (list "assert-quest" "market-supply" "completed")
    (list "assert-quest-progress" "market-supply" "1" "3" "3")
    (list "assert-xp" "45")
    (list "assert-bag" "item/food/meat" "2")
    (list "assert-bag" "item/medicine/salve" "1")
    (list "close-dialog")

    (list "note" "J 任务日志里这条支线显示已完成，证明新地图的内容在游戏里能查看" "2.4")
    (list "press" "J")
    (list "assert-quest-panel" "open")
    (list "assert-quest-panel-state" "market-supply" "completed")
    (list "assert-quest-panel-text" "market-supply" "完成")
    (list "press" "J")

    (list "note" "回程：西边的门通旧渡口，落点仍在回程门旁" "2.2")
    (list "walk" "gate-to-oldford")
    (list "move" "move_left" "oldford")
    (list "assert-map" "oldford")
    (list "assert-near" "gate-to-farshore")

    (list "gm" "speed 1")
    (list "note" "验收完成：渡船重开后对岸能过、能看、能接任务，剧情有了真正的落点" "2.0")))
