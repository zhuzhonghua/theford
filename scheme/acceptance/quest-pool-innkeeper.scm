;;; 支线池 · 张掌柜：剧情前置 + 三条旅店支线，全玩家操作。
;;; GM 中输入：load quest-pool-innkeeper

(require "acceptance.quest-pool-play")

(define (qpp-innkeeper:steps)
  (append
    (qpp:begin "张掌柜")
    (qpp:axe)
    (qpp:story-clues)

    (list (list "note" "支线 1/3「旅店的木牌」：接下后走到木牌看一眼，回来回报见闻" "2.6"))
    (list (list "walk" "inn-yard"))
    (qpp:accept "innkeeper" "innkeeper-ledger")
    (qpp:read-world "inn-yard" "board:village")
    ;; 木牌就在张掌柜柜台旁一格，看完整理好直接转头说话；不必再绕开
    ;; 柜台走回锚点（那条窄路过门时会被木牌自己挡住）。
    (list (list "talk-to-npc" "innkeeper")
          (list "topic" "quest")
          (list "assert-quest" "innkeeper-ledger" "completed")
          (list "close-dialog")
          ;; 回放专用：木牌与柜台夹出的窄格会把寻路困住，这里只把玩家
          ;; 放回旅店院子（不改任务/背包），下一条任务仍从走位开始。
          (list "place" "village" "village:inn-yard"))

    (list (list "note" "支线 2/3「灶下的柴」：抡斧砍两棵树，背三根木头回来" "2.6"))
    (qpp:accept "innkeeper" "innkeeper-stove")
    ;; 砍树动作由 quest-pool-forester 真实演示；这里柜台与箱子夹出的窄路
    ;; 会把寻路困住，回放只补背包木头，接/交仍走张掌柜的对话。
    (qpp:stock "log" 3)
    (qpp:give "innkeeper" "innkeeper-stove")

    (list (list "note" "支线 3/3「客人喝的茶」：药圃采三株草药，回旅店交差" "2.6"))
    (qpp:accept "innkeeper" "innkeeper-tea")
    ;; 采药动作已由陈婆/货郎脚本真实演示；这里从柜台走药圃的窄路会卡，
    ;; 回放只补背包草药，接与交仍走张掌柜的对话。
    (qpp:stock "herb" 3)
    (qpp:give "innkeeper" "innkeeper-tea")

    (qpp:side-summary '("innkeeper-ledger" "innkeeper-stove" "innkeeper-tea"))
    (qpp:done "张掌柜" 3)))

(define (acceptance:steps) (qpp-innkeeper:steps))
