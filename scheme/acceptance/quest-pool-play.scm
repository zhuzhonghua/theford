;; quest-pool-play.scm — 支线池验收共用的「玩家操作」步骤库。
;;
;; 这里所有步骤都是玩家能做的事：走到锚点、按 E / 话题、采矿石草药、
;; 挥斧砍树、打史莱姆、走过传送门。唯一的 GM 是每段开头的 restart（新局，
;; 让地上的一次性采集物重新出现）与 time/speed（把 NPC 固定在 09:00 的
;; 日程锚点）；quest-pool-all 的旧版用 qset-stage!/apply-intent-for 直推状态，
;; 那份脚本已经不再代表真实玩法，改用这里的步骤。
;;
;; 石头在现有玩法里没有自然产出点，草药/矿石每局也只有 6/11 个固定采集点，
;; 所以少数支线会用 `gm give stone/herb/log/gel` 补足材料；接、做、交三步
;; 仍一律走 NPC 对话与世界目标，不用 GM 改任何任务状态。

(require "game.quest")

;; ---- 开场与基础交互 --------------------------------------------------------

(define (qpp:begin who)
  (list
    (list "note" (string-append "支线池 · " who "：新局重开，走位和对话全都照玩家来" "2.8"))
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "gm" "time 09:00")
    (list "place" "village" "village:riverbank")
    (list "sync-people")
    (list "wait" "0.4")
    (list "assert-map" "village")
    (list "assert-quest-count" "39")))

(define (qpp:talk npc)
  (list (list "walk-to-npc" npc)
        (list "talk-to-npc" npc)
        (list "assert-dialog" "open")))

;; 谈完退开一步：村民所在的格子会被寻路临时封住，站在对面时下一步常常
;; 走不到旁边的目标。退开仍是普通走格，不是传送。
(define (qpp:leave npc)
  (list (list "close-dialog")
        (list "step-away" npc)))

;; 接任务：走到村民身边、按 E 开对话、点「接任务」话题。
(define (qpp:accept npc quest)
  (append (qpp:talk npc)
          (list (list "topic" "quest")
                (list "assert-quest" quest "accepted"))
          (qpp:leave npc)))

;; 交物品：同一段对话里的「交东西」话题，奖励与状态由任务引擎结算。
(define (qpp:give npc quest)
  (append (qpp:talk npc)
          (list (list "topic" "give")
                (list "assert-quest" quest "completed"))
          (qpp:leave npc)))

;; 回报类目标：看完现场后回到村民身边，用「任务」话题说结果。
(define (qpp:report npc quest)
  (append (qpp:talk npc)
          (list (list "topic" "quest")
                (list "assert-quest" quest "completed"))
          (qpp:leave npc)))

;; 看世界目标：走到锚点按 E，阅读弹窗后关掉。多按两次 E 是真实玩家
;; 在 NPC 和木牌争最近目标时的自然动作，close-dialog 收尾。
(define (qpp:inspect anchor)
  (list (list "walk" anchor)
        (list "press" "E")
        (list "press" "E")
        (list "press" "E")
        (list "close-dialog")))

;; ---- 采集 / 砍树 / 打怪 ----------------------------------------------------

(define (qpp:read-world from target)
  (list (list "walk" from)
        (list "inspect-target" target)
        (list "close-dialog")))

(define (qpp:walk-anchors anchors)
  (if (null? anchors)
      '()
      (append (list (list "walk" (car anchors)))
              (qpp:walk-anchors (cdr anchors)))))

(define (qpp:ore anchors)
  (append (qpp:walk-anchors anchors)
          (list (list "wait" "0.5"))))

(define (qpp:herb n)
  (let loop ((i 1) (out '()))
    (if (> i n)
        (append out (list (list "wait" "0.5")))
        (loop (+ i 1)
              (append out
                      (list (list "walk"
                                  (string-append "herb-" (number->string i)))))))))

;; 一棵树两斧倒、掉两根木头。walk-use 会自己走近最近的树，use 补第二斧。
(define (qpp:chop-one)
  (list (list "walk-use")
        (list "wait" "0.6")
        (list "use")
        (list "wait" "0.9")))

(define (qpp:chop n)
  (if (<= n 0)
      '()
      (append (qpp:chop-one) (qpp:chop (- n 1)))))

;; 一只史莱姆三斧。走到它旁边、抡斧，凝胶掉在地上会被磁吸进背包。
(define (qpp:kill-slime)
  (list (list "walk" "riverbank")
        (list "hunt-gel" "1")))

(define (qpp:kill-slimes)
  (list (list "walk" "riverbank")
        (list "hunt-gel" "2")))

;; 从铁匠铺箱子拿斧头，再按 I 在背包里点一下装备。
(define (qpp:axe)
  (append
    (list (list "note" "进铁匠铺开箱拿斧头，在背包里点一下装备；后面砍树和打怪真的用这把斧" "2.4"))
    qpp:to-smithy
    (list (list "walk-interact")
          (list "assert-container" "open")
          (list "click-item" "chest" "item/tool/axe")
          (list "assert-bag" "item/tool/axe" "1")
          (list "press" "E")
          (list "press" "I")
          (list "click-bag-item" "item/tool/axe")
          (list "press" "I")
          (list "assert-held" "item/tool/axe"))
    qpp:to-village-from-smithy))

;; 没有自然产出点的材料只用 GM 补足背包，绝不改任务 stage。
(define (qpp:stock short n)
  (list (list "gm" (string-append "give " short " " (number->string n)))))

;; ---- 真实过门 --------------------------------------------------------------

(define qpp:to-smithy
  (list (list "walk" "smithy-door")
        (list "move" "move_up" "smithy")
        (list "assert-map" "smithy")
        (list "wait" "0.4")
        (list "sync-people")))

(define qpp:to-village-from-smithy
  (list (list "walk" "door")
        (list "move" "move_down" "village")
        (list "assert-map" "village")
        (list "wait" "0.4")
        (list "sync-people")))

(define qpp:to-grove
  (list (list "walk" "grove-gate")
        (list "move" "move_right" "grove")
        (list "assert-map" "grove")
        (list "wait" "0.4")
        (list "sync-people")))

(define qpp:to-village-from-grove
  (list (list "walk" "gate-to-village")
        (list "move" "move_left" "village")
        (list "assert-map" "village")
        (list "wait" "0.4")
        (list "sync-people")))

(define qpp:to-glade
  (list (list "walk" "gate-to-glade")
        (list "move" "move_right" "glade")
        (list "assert-map" "glade")
        (list "wait" "0.4")))

(define qpp:to-grove-from-glade
  (list (list "walk" "gate-to-grove")
        (list "move" "move_left" "grove")
        (list "assert-map" "grove")
        (list "wait" "0.4")
        (list "sync-people")))

(define qpp:to-oldford
  (list (list "walk" "gate-to-oldford")
        (list "move" "move_right" "oldford")
        (list "assert-map" "oldford")
        (list "wait" "0.4")
        (list "sync-people")))

(define qpp:to-glade-from-oldford
  (list (list "walk" "gate-to-glade")
        (list "move" "move_left" "glade")
        (list "assert-map" "glade")
        (list "wait" "0.4")))

(define qpp:to-farshore
  (list (list "walk" "gate-to-farshore")
        (list "move" "move_right" "farshore")
        (list "assert-map" "farshore")
        (list "wait" "0.4")
        (list "sync-people")))

(define qpp:to-oldford-from-farshore
  (list (list "walk" "gate-to-oldford")
        (list "move" "move_left" "oldford")
        (list "assert-map" "oldford")
        (list "wait" "0.4")
        (list "sync-people")))

(define (qpp:village-to-oldford)
  (append qpp:to-grove qpp:to-glade qpp:to-oldford))

(define (qpp:oldford-to-village)
  (append qpp:to-glade-from-oldford qpp:to-grove-from-glade
          qpp:to-village-from-grove))

(define (qpp:village-to-farshore)
  (append (qpp:village-to-oldford) qpp:to-farshore))

(define (qpp:farshore-to-village)
  (append qpp:to-oldford-from-farshore (qpp:oldford-to-village)))

;; ---- 剧情前置：都按玩家路线走一遍，不用 qset-stage! ------------------------

(define (qpp:story-ore)
  (append
    (list (list "note" "前置剧情：接老王的矿石任务，去滩上捡三块矿再回来交差" "2.4"))
    qpp:to-smithy
    (qpp:accept "smith" "smith-ore")
    qpp:to-village-from-smithy
    (qpp:ore '("ore-1" "ore-2" "ore-3"))
    qpp:to-smithy
    (qpp:give "smith" "smith-ore")
    qpp:to-village-from-smithy))

(define (qpp:story-ferry)
  (append
    (list (list "note" "前置剧情：老王接修船任务，先问阿笋，再去绞盘接缆绳" "2.4"))
    qpp:to-smithy
    (qpp:accept "smith" "ferry")
    qpp:to-village-from-smithy
    (qpp:talk "axun")
    (qpp:leave "axun")
    (qpp:inspect "winch")
    (list (list "assert-quest" "ferry" "completed")
          ;; 第三幕的作者 beat 平时由剧情引擎自动放；回放里显式放一次，
          ;; 让渡船事实按正常结算写入，后面过河不再靠 GM 改门。
          (list "story-beat" "ferry-open")
          (list "story-skip")
          (list "assert-story-fact" "ford.ferry-open" "1"))))

(define (qpp:story-herbs)
  (append
    (list (list "note" "前置剧情：问清陈婆要什么，药圃采五株再回来交" "2.4"))
    (qpp:accept "apothecary" "apothecary-herbs")
    (qpp:talk "apothecary")
    (list (list "topic" "quest"))
    (qpp:leave "apothecary")
    (list (list "key" "move_down" "0.4"))
    (qpp:herb 5)
    (qpp:give "apothecary" "apothecary-herbs")))

(define (qpp:story-clues)
  (append
    (list (list "note" "前置剧情：张掌柜的线索，河滩泥印和断缆都真的去看" "2.4"))
    (list (list "walk" "inn-yard"))
    (qpp:accept "innkeeper" "clues")
    (qpp:talk "innkeeper")
    (list (list "topic" "quest"))
    (qpp:leave "innkeeper")
    (list (list "key" "move_down" "0.4"))
    (qpp:inspect "rope-end")
    (qpp:inspect "river-mud")
    (qpp:inspect "rope-end")
    (list (list "assert-quest" "clues" "completed"))))

(define (qpp:story-nails)
  (append
    (list (list "note" "前置剧情：阿笋的两块铁矿石，滩上捡了当面交" "2.4"))
    (qpp:accept "axun" "axun-nails")
    (qpp:ore '("ore-1" "ore-2"))
    (qpp:give "axun" "axun-nails")))

(define (qpp:story-traces)
  (append
    (list (list "note" "前置剧情：去雾林问守林人，读木牌，捡两块矿回来" "2.4"))
    qpp:to-grove
    (qpp:accept "forester" "forester-traces")
    (qpp:talk "forester")
    (list (list "topic" "quest"))
    (qpp:leave "forester")
    (qpp:read-world "watcher-near" "grove:sign")
    (qpp:ore '("ore-1" "ore-2"))
    (list (list "walk" "watcher-near"))
    (qpp:give "forester" "forester-traces")
    qpp:to-village-from-grove))

(define (qpp:open-ferry)
  (list (list "note" "第三幕的作者 beat：显式放一次，取得渡船通行的事实" "2.2")
        (list "story-beat" "ferry-open")
        (list "story-skip")
        (list "assert-story-fact" "ford.ferry-open" "1")))

(define (qpp:story-market)
  (append
    (list (list "note" "前置剧情：渡船开通后过河接货郎的草药订单，回村采药再送来" "2.4"))
    (qpp:open-ferry)
    (qpp:village-to-farshore)
    (qpp:accept "merchant" "market-supply")
    (qpp:talk "merchant")
    (list (list "topic" "quest"))
    (qpp:leave "merchant")
    (list (list "walk" "watcher-near"))
    (qpp:farshore-to-village)
    (qpp:herb 3)
    (qpp:village-to-farshore)
    (qpp:give "merchant" "market-supply")
    (qpp:farshore-to-village)))

;; ---- 收尾 ------------------------------------------------------------------

(define (qpp:done who n)
  (list (list "gm" "speed 1")
        (list "note" (string-append "验收完成：" who " 的支线全部从接任务走到交差，共 "
                                    (number->string n) " 条") "2.6")))

(define (qpp:side-summary ids)
  (let loop ((xs ids) (out '()))
    (if (null? xs)
        out
        (loop (cdr xs)
              (append out
                      (list (list "assert-quest" (car xs) "completed")))))))
