;; quest-templates.scm — side-quest pool: one compact row per side quest.
;;
;; The story chains in data/quests.scm stay hand-written (their dialogue is
;; plot-critical). Everything in *side-quest-rows* is an ordinary one-off job:
;; accept → ask / inspect / collect → hand in → reward, with no story facts,
;; no world mutation and no new NPC/map. A row names the giver, the verb shape,
;; the item or target and a couple of original lines; `quest-pool:make` expands
;; it into the same table shape the quest engine has always read.
;;
;; Four shapes:
;;   fetch       collect N of an item, hand it in
;;   ask-fetch   ask the giver, then collect N and hand it in
;;   site-fetch  inspect a named world object, then collect N and hand it in
;;   errand      inspect a named world object, then report back to the giver
;;
;; Adding a side quest means adding one row here and its id to *side-quest-ids*;
;; no engine, Godot, save or scene change is involved.

(require "game.util")
(require "game.data.dialogue")
(require "game.npcs")

;; ---- compact row helpers ----------------------------------------------------

(define (pool-display row)
  (npc-display (table-ref row 'giver 'nobody)))

(define (pool-pack row)
  (table-ref row 'pack "东西"))

(define (pool-need row)
  (table-ref row 'need 1))

(define (pool-line row key fallback)
  (let ((s (table-ref row key "")))
    (if (string=? s "") fallback s)))

(define (pool-greet row)
  (string-append (pool-display row) "：" (pool-line row 'greet (table-ref row 'detail ""))))

(define (pool-topics-offer)
  (append *default-topics* '((quest . "接任务"))))

(define (pool-topics-quest label)
  (append *default-topics* (list (cons 'quest label))))

(define (pool-topics-give label)
  (append *default-topics* (list (cons 'give label))))

(define (pool-collect row)
  (table
    (done
      (text = (pool-pack row))
      (kind = 'count)
      (type = (table-ref row 'item ""))
      (need = (pool-need row)))))

(define (pool-ask row)
  (table
    (ask
      (text = (pool-line row 'ask-text "问问这位的托付"))
      (kind = 'talk)
      (need = 1))))

(define (pool-see row)
  (table
    (see
      (text = (pool-line row 'target-text "查看现场"))
      (kind = 'target)
      (target = (table-ref row 'target ""))
      (need = 1))))

(define (pool-objectives row)
  (let ((kind (table-ref row 'kind 'fetch)))
    (cond ((eq? kind 'fetch) (pool-collect row))
          ((eq? kind 'ask-fetch) (table-merge (pool-ask row) (pool-collect row)))
          ((eq? kind 'site-fetch) (table-merge (pool-see row) (pool-collect row)))
          (else (table-merge (pool-see row) (pool-ask row))))))

(define (table-merge a b)
  (let loop ((xs (hash-table->alist b)))
    (if (null? xs)
        a
        (begin (hash-table-set! a (caar xs) (cdar xs)) (loop (cdr xs))))))

(define (pool-objective-order row)
  (let ((kind (table-ref row 'kind 'fetch)))
    (cond ((eq? kind 'fetch) '(done))
          ((eq? kind 'ask-fetch) '(ask done))
          ((eq? kind 'site-fetch) '(see done))
          (else '(see ask)))))

(define (pool-hints row)
  (let ((who (pool-display row)))
    (table
      (accepted = (string-append who "的托付有了着落，简短回应，语气平和。"))
      (rejected = (string-append who "必须拒绝，例如：这事你还没答应呢。"))
      (ignored = (string-append "只是闲聊，" who "正常回应即可。")))))

(define (pool-reasons row)
  (let ((who (pool-display row))
        (pack (pool-pack row)))
    (table
      (accept-ok = (string-append "玩家答应帮" who "的忙"))
      (accept-dup = "这事已经答应过了")
      (accept-done = "这件事早就办完了")
      (talk-progress = (string-append "问清了" who "的托付"))
      (target-progress = (string-append "查看了" (pool-line row 'target-text "现场")))
      (give-empty = (string-append "玩家背上没有" pack))
      (give-not-accepted = (string-append "还没答应" who "，不能交东西"))
      (give-done = "这事已经交差了")
      (give-partial = (string-append "收下 {n} 份" pack "（{delivered} / {need}）"))
      (idle = "闲聊，不动状态"))))

;; The first accepted stage differs by shape; the third stage only exists for
;; shapes with a two-step objective. Every row still ends at stage 100.
(define (pool-stage20 row)
  (let* ((kind (table-ref row 'kind 'fetch))
         (who (pool-display row))
         (pack (pool-pack row))
         (need (number->string (pool-need row))))
    (cond
      ((eq? kind 'fetch)
       (table
         (state = 'accepted)
         (greet = (string-append who "：" pack "找着了没有？"))
         (quest-text = (string-append "任务：" (table-ref row 'detail "")
                                      "（已交 {delivered} / {need}，背上还有 {carried} 份）"))
         (say = (pool-line row 'say-active
                  (string-append "就是" pack "，" need "份就够，找着了拿来我这儿。")))
         (objective = 'done)
         (say-reject = (string-append pack "还没凑齐呢。"))
         (topics-carry = (pool-topics-give (string-append "交" pack "（背上 {carried} 份）")))
         (topics-empty = (pool-topics-quest "聊聊进度"))
         (on-give-complete = 100)))
      ((eq? kind 'ask-fetch)
       (table
         (state = 'accepted)
         (greet = (string-append who "：你先听我把话说完。"))
         (quest-text = (string-append "任务：" (pool-line row 'ask-text "问问这位的托付")))
         (say = (pool-line row 'say-ask "先问清楚要什么，再动手不迟。"))
         (objective = 'ask)
         (say-reject = "先听我把话说完呀。")
         (topics-empty = (pool-topics-quest (pool-line row 'ask-text "问问这件事")))
         (on-talk-complete = 30)))
      ((eq? kind 'site-fetch)
       (table
         (state = 'accepted)
         (greet = (string-append who "：那地方你去看过了？"))
         (quest-text = (string-append "任务：" (pool-line row 'target-text "查看现场")))
         (say = (pool-line row 'say-see "先去看看，回来再说起别的。"))
         (objective = 'see)
         (say-reject = "那地方还没看过呢。")
         (topics-empty = (pool-topics-quest "聊聊这件事"))
         (on-target-complete = 30)))
      (else
       (table
         (state = 'accepted)
         (greet = (string-append who "：那地方你去看过了？"))
         (quest-text = (string-append "任务：" (pool-line row 'target-text "查看现场")))
         (say = (pool-line row 'say-see "先去看看，回来告诉我一声。"))
         (objective = 'see)
         (say-reject = "那地方还没看过呢。")
         (topics-empty = (pool-topics-quest "聊聊这件事"))
         (on-target-complete = 30))))))

(define (pool-stage30 row)
  (let* ((kind (table-ref row 'kind 'fetch))
         (who (pool-display row))
         (pack (pool-pack row)))
    (if (eq? kind 'errand)
        (table
          (state = 'accepted)
          (greet = (string-append who "：看完了就回来说一声。"))
          (quest-text = (string-append "任务：回去告诉" who "你的见闻"))
          (say = "看完了，回去跟他/她说一声吧。")
          (objective = 'ask)
          (say-reject = "话还没带回呢。")
          (topics-empty = (pool-topics-quest "回报见闻"))
          (on-talk-complete = 100))
        (table
          (state = 'accepted)
          (greet = (string-append who "：" pack "带来了么？"))
          (quest-text = (string-append "任务：" (table-ref row 'detail "")
                                       "（已交 {delivered} / {need}，背上还有 {carried} 份）"))
          (say = (pool-line row 'say-active
                   (string-append "就是" pack "，凑够了拿来我这儿。")))
          (objective = 'done)
          (say-reject = (string-append pack "还没凑齐呢。"))
          (topics-carry = (pool-topics-give (string-append "交" pack "（背上 {carried} 份）")))
          (topics-empty = (pool-topics-quest "聊聊进度"))
          (on-give-complete = 100)))))

(define (pool-stage100 row)
  (let ((who (pool-display row)))
    (table
      (state = 'completed)
      (greet = (string-append who "：这事多亏你搭手。"))
      (quest-text = (string-append "任务：完成！" (table-ref row 'title "这件差事") "办妥了。"))
      (say = (pool-line row 'say-done "办得漂亮，这点心意你收下。"))
      (say-reject = "这事早办完了，快去忙你的吧。")
      (topics = *default-topics*)
      (reward = (table
                  (xp = (table-ref row 'xp 15))
                  (items = (table-ref row 'reward #f))))
      (complete = #t))))

;; Build the same quest table shape as the story quests.
(define (quest-pool:make row)
  (let* ((kind (table-ref row 'kind 'fetch))
         (stages (table
                   (10
                     (state = 'not-offered)
                     (greet = (pool-greet row))
                     (quest-text = (string-append "任务：未接（找" (pool-display row) "聊聊）"))
                     (say-reject = "这事你还没答应呢。")
                     (say = (pool-line row 'say-offer
                              (string-append (table-ref row 'detail "") "顺路的话，帮我一把。")))
                     (on-accept = 20)
                     (topics = (pool-topics-offer)))
                   (100
                     (state = 'completed)
                     (greet = "")
                     (quest-text = ""))))
         ;; The `table` macro only accepts field pairs under a key, so runtime
         ;; stage tables are attached with the hash-table API instead.
         (unused (begin
                   (hash-table-set! stages 20 (pool-stage20 row))
                   (hash-table-set! stages 100 (pool-stage100 row))))
         (stages-all (if (eq? kind 'fetch)
                         stages
                         (begin (hash-table-set! stages 30 (pool-stage30 row)) stages))))
    (table
      (title = (table-ref row 'title "村里的差事"))
      (giver = (table-ref row 'giver 'nobody))
      (start = 10)
      (pack-item = (pool-pack row))
      (accept-text = (string-append "这事我接了，" (pool-pack row) "我给你找来。"))
      (give-text = (string-append "东西带来了，你点点数。"))
      (objective-order = (pool-objective-order row))
      (hints = (pool-hints row))
      (reasons = (pool-reasons row))
      (objectives = (pool-objectives row))
      (stages = stages-all))))

(define (quest-pool:merge base rows)
  (let loop ((xs rows))
    (if (null? xs)
        base
        (let* ((row (car xs))
               (id (table-ref row 'id)))
          (hash-table-set! base id (quest-pool:make row))
          (loop (cdr xs))))))

;; ---- the pool ---------------------------------------------------------------
;;
;; Text is original to this project. Only verbs/shapes from the existing quest
;; engine are reused; no other game's names, places or lines are copied.

(define *side-quest-rows*
  (list
    ;; 老王：炉火、淬火与旧渡船上的铁活
    (table (id = 'smith-firewood) (title = "炉边的柴") (giver = 'smith)
           (kind = 'fetch) (item = "item/material/log") (pack = "木头") (need = 2)
           (xp = 14) (detail = "老王说炉膛里的柴快见底了。")
           (say-done = "柴够烧一晚了。炉子旺，打出来的东西才硬。"))
    (table (id = 'smith-quench) (title = "淬火的水") (giver = 'smith)
           (kind = 'fetch) (item = "item/material/gel") (pack = "凝胶") (need = 2)
           (xp = 22) (reward = (table (type = "item/food/meat") (count = 1)))
           (detail = "老王要两份凝胶，说淬出来的刃口更耐磕。")
           (say-done = "凝胶收下了。凉意压得住火，淬出来的刃口更稳。"))
    (table (id = 'smith-stele) (title = "石碑上的铆钉") (giver = 'smith)
           (kind = 'site-fetch) (target = "ferry-stele") (target-text = "看看渡口石碑的底座")
           (item = "item/material/ore") (pack = "铁矿石") (need = 1)
           (xp = 18) (detail = "老王惦记石碑底座上那几颗铆钉。")
           (say-see = "先看石碑底座，看完再回来跟我说。"))

    ;; 陈婆：雨季备药、药臼与河边的湿气
    (table (id = 'apothecary-rainherb) (title = "雨季的药草") (giver = 'apothecary)
           (kind = 'ask-fetch) (ask-text = "问问陈婆雨季要备什么")
           (item = "item/material/herb") (pack = "草药") (need = 4)
           (xp = 20) (reward = (table (type = "item/medicine/salve") (count = 1)))
           (detail = "陈婆说入雨前得多备几副药。")
           (say-ask = "雨一下就是几天，药草得先晒够。"))
    (table (id = 'apothecary-bowl) (title = "药臼的垫石") (giver = 'apothecary)
           (kind = 'fetch) (item = "item/material/stone") (pack = "石头") (need = 2)
           (xp = 16) (reward = (table (type = "item/food/meat") (count = 1)))
           (detail = "陈婆的药臼底下垫的两块石头被水冲走了。")
           (say-done = "垫稳了，捣药时手就不打滑。"))
    (table (id = 'apothecary-gel) (title = "外敷的凉意") (giver = 'apothecary)
           (kind = 'fetch) (item = "item/material/gel") (pack = "凝胶") (need = 1)
           (xp = 18) (detail = "陈婆说凝胶兑采来的草，敷在伤处最清爽。")
           (say-done = "这一份就够调一小罐，敷伤时记得薄薄一层。"))

    ;; 张掌柜：旅店的账、柴与待客的茶
    (table (id = 'innkeeper-ledger) (title = "旅店的木牌") (giver = 'innkeeper)
           (kind = 'errand) (target = "board:village") (target-text = "看看旅店旁的木牌")
           (xp = 18) (detail = "张掌柜让人把新价目写在木牌上，想听听你的看法。")
           (say-see = "木牌上那几行字，看完回来跟我说说。"))
    (table (id = 'innkeeper-stove) (title = "灶下的柴") (giver = 'innkeeper)
           (kind = 'fetch) (item = "item/material/log") (pack = "木头") (need = 3)
           (xp = 20) (reward = (table (type = "item/food/meat") (count = 2)))
           (detail = "张掌柜说灶下没柴，客人要喝口热的都难。")
           (say-done = "柴堆齐了，今晚的汤能一直温着。"))
    (table (id = 'innkeeper-tea) (title = "客人喝的茶") (giver = 'innkeeper)
           (kind = 'fetch) (item = "item/material/herb") (pack = "草药") (need = 3)
           (xp = 18) (reward = (table (type = "item/food/meat") (count = 1)))
           (detail = "张掌柜想给晚到的客人煮一壶草药茶。")
           (say-done = "茶香出来了，客人进门就暖半截。"))

    ;; 阿笋：断缆与村口的小活
    (table (id = 'axun-cut-end) (title = "那一截断口") (giver = 'axun)
           (kind = 'errand) (target = "rope-end") (target-text = "再去看看那截断缆")
           (xp = 16) (detail = "阿笋想让你再去看一眼那截断缆。")
           (say-see = "……那截绳头，我总想再看一次。你替我去瞧瞧。"))
    (table (id = 'axun-pebbles) (title = "口袋里的石子") (giver = 'axun)
           (kind = 'fetch) (item = "item/material/stone") (pack = "石头") (need = 3)
           (xp = 15) (reward = (table (type = "item/food/meat") (count = 1)))
           (detail = "阿笋说想凑几颗圆石子压住那截旧绳头。")
           (say-done = "石子压住了，绳头就不会被风翻起来。"))

    ;; 守林人：雾林里的路标与枝丫
    (table (id = 'forester-board) (title = "雾林的路标") (giver = 'forester)
           (kind = 'site-fetch) (target = "grove:sign") (target-text = "读一读雾林的木牌")
           (item = "item/material/herb") (pack = "草药") (need = 2)
           (xp = 22) (detail = "守林人说雾天的路标该重新描一遍。")
           (say-see = "木牌在林子中间，先看清上面写了什么。"))
    (table (id = 'forester-boughs) (title = "围栏的枝丫") (giver = 'forester)
           (kind = 'fetch) (item = "item/material/log") (pack = "木头") (need = 3)
           (xp = 18) (reward = (table (type = "item/food/meat") (count = 1)))
           (detail = "守林人要几根枝丫补林边的围栏。")
           (say-done = "围栏补上了，鹿就不会踩进药地。"))
    (table (id = 'forester-old-tree) (title = "古树下的记号") (giver = 'forester)
           (kind = 'errand) (target = "grove:ancient-tree") (target-text = "看看雾林古树的树根")
           (xp = 20) (detail = "守林人说古树根上有旧刻痕，想让人辨认。")
           (say-see = "树根那道刻痕，年份久，你自己去看清楚。"))

    ;; 老渡工：旧渡口的水位、缆与灯
    (table (id = 'ferryman-firewood) (title = "守夜的柴") (giver = 'ferryman)
           (kind = 'fetch) (item = "item/material/log") (pack = "木头") (need = 2)
           (xp = 18) (detail = "老渡工说栈桥上守夜要生一堆小火。")
           (say-done = "柴留在这儿，夜里风大，火别灭了。"))
    (table (id = 'ferryman-tide) (title = "水位木牌") (giver = 'ferryman)
           (kind = 'site-fetch) (target = "oldford:sign") (target-text = "读一读旧渡口的木牌")
           (item = "item/material/stone") (pack = "石头") (need = 2)
           (xp = 24) (detail = "老渡工说水位涨落，木牌上的旧字得有人记着。")
           (say-see = "木牌写着往年水位，先看清楚再回来。"))
    (table (id = 'ferryman-lantern) (title = "灯里的油") (giver = 'ferryman)
           (kind = 'fetch) (item = "item/material/gel") (pack = "凝胶") (need = 2)
           (xp = 20) (reward = (table (type = "item/medicine/salve") (count = 1)))
           (detail = "老渡工说栈桥的灯暗了，想找点能燃的替换。")
           (say-done = "灯亮起来了。你那一瓶药膏也拿好，河风割手。"))
    (table (id = 'ferryman-driftwood) (title = "漂来的木根") (giver = 'ferryman)
           (kind = 'errand) (target = "oldford:ancient-tree") (target-text = "看看旧渡口的老树")
           (xp = 18) (detail = "老渡工说老树根被水冲得露了出来，想让人看看。")
           (say-see = "去看看老树根，回来告诉我水线到哪儿了。"))

    ;; 货郎：对岸开张后的杂活
    (table (id = 'merchant-tea-herb) (title = "开张的草药") (giver = 'merchant)
           (kind = 'ask-fetch) (ask-text = "问问货郎铺子缺什么")
           (item = "item/material/herb") (pack = "草药") (need = 4)
           (xp = 24) (reward = (table (type = "item/food/meat") (count = 2)))
           (detail = "货郎说新铺子开张，货架上还缺几把草药。")
           (say-ask = "渡口那边的草药最好，先问清楚要几株。"))
    (table (id = 'merchant-wax) (title = "货箱的封蜡") (giver = 'merchant)
           (kind = 'fetch) (item = "item/material/gel") (pack = "凝胶") (need = 2)
           (xp = 22) (reward = (table (type = "item/medicine/salve") (count = 1)))
           (detail = "货郎说封箱的蜡不够了，凝胶能凑合顶一阵。")
           (say-done = "封好了，这趟货过河不会受潮。"))
    (table (id = 'merchant-crate) (title = "新货箱") (giver = 'merchant)
           (kind = 'fetch) (item = "item/material/log") (pack = "木头") (need = 3)
           (xp = 20) (detail = "货郎要三根木头钉几只新箱子。")
           (say-done = "箱子有了，下一船货就能摆得整齐。"))
    (table (id = 'merchant-market-sign) (title = "集市的新招牌") (giver = 'merchant)
           (kind = 'site-fetch) (target = "farshore:sign") (target-text = "读一读对岸集市的木牌")
           (item = "item/material/ore") (pack = "铁矿石") (need = 2)
           (xp = 26) (detail = "货郎想给集市换块新招牌，先让人看看旧牌。")
           (say-see = "旧牌在对岸边，看完再回来商量怎么写。"))
    (table (id = 'merchant-weight) (title = "秤上的压石") (giver = 'merchant)
           (kind = 'fetch) (item = "item/material/stone") (pack = "石头") (need = 3)
           (xp = 20) (reward = (table (type = "item/food/meat") (count = 1)))
           (detail = "货郎说新秤缺一块压石，称草药时总晃。")
           (say-done = "压石稳了，称给客人看也公道。"))

    ;; S1 腹地三住民：每条仍只写一行数据，复用既有四种形态与物品类型。
    ;; 石磨伯（河湾水磨）
    (table (id = 'miller-sacks) (title = "磨坊的木斗") (giver = 'miller)
           (kind = 'fetch) (item = "item/material/log") (pack = "木头") (need = 2)
           (xp = 20) (reward = (table (type = "item/food/meat") (count = 1)))
           (detail = "石磨伯说木斗裂了，想找两根木头重做。")
           (say-done = "木斗箍好了，磨面时不会漏。这点干粮你收着。"))
    (table (id = 'miller-old-tree) (title = "水渠的老树") (giver = 'miller)
           (kind = 'errand) (target = "millbank:ancient-tree") (target-text = "看看水渠边那棵老树")
           (xp = 18) (detail = "石磨伯说老树根把水渠挡窄了，想让人去看看。")
           (say-see = "去水渠边看看老树根，回来告诉我水线到哪儿。"))
    (table (id = 'miller-lamp) (title = "夜磨的灯") (giver = 'miller)
           (kind = 'fetch) (item = "item/material/gel") (pack = "凝胶") (need = 2)
           (xp = 22) (reward = (table (type = "item/medicine/salve") (count = 1)))
           (detail = "石磨伯说夜里磨坊的灯暗了，想找些能燃的替换。")
           (say-done = "灯亮了，夜磨也不用摸黑。药膏给你，河风割手。"))

    ;; 陶娘（陶窑坡）
    (table (id = 'potter-firewood) (title = "窑里的柴") (giver = 'potter)
           (kind = 'fetch) (item = "item/material/log") (pack = "木头") (need = 2)
           (xp = 20) (reward = (table (type = "item/food/meat") (count = 1)))
           (detail = "陶娘说窑火快断了，要两根干木头。")
           (say-done = "柴够烧一窑，这批陶胚总算能出窑。"))
    (table (id = 'potter-stones) (title = "窑底的垫石") (giver = 'potter)
           (kind = 'fetch) (item = "item/material/stone") (pack = "石头") (need = 2)
           (xp = 18) (detail = "陶娘说窑底垫石裂了，想换两块。")
           (say-done = "垫石稳了，火就走得匀。"))
    (table (id = 'potter-kiln-sign) (title = "窑场的木牌") (giver = 'potter)
           (kind = 'site-fetch) (target = "kiln:sign") (target-text = "读一读窑场的木牌")
           (item = "item/material/herb") (pack = "草药") (need = 2)
           (xp = 22) (detail = "陶娘想重描窑场的木牌，先让人看看旧字，顺手带两株草药。")
           (say-see = "木牌在坡上，先看清楚写了什么，再回来跟我讲。"))

    ;; 老顾（河湾果园）
    (table (id = 'gardener-props) (title = "果树的支架") (giver = 'gardener)
           (kind = 'fetch) (item = "item/material/log") (pack = "木头") (need = 3)
           (xp = 20) (reward = (table (type = "item/food/meat") (count = 2)))
           (detail = "老顾说新结果的枝条压弯了，要用木头撑一撑。")
           (say-done = "支架绑好了，枝头能喘口气。两个干粮拿着路上吃。"))
    (table (id = 'gardener-herbs) (title = "驱虫的草") (giver = 'gardener)
           (kind = 'fetch) (item = "item/material/herb") (pack = "草药") (need = 3)
           (xp = 20) (detail = "老顾说果园起了虫，要几株草药熏一熏。")
           (say-done = "草药挂上树，虫子就少多了。"))
    (table (id = 'gardener-old-tree) (title = "果园的老树") (giver = 'gardener)
           (kind = 'errand) (target = "orchard:ancient-tree") (target-text = "看看果园的老树")
           (xp = 18) (detail = "老顾说老树的根露出来了，想让人去看看。")
           (say-see = "去果园里看看老树根，回来跟我说一声。"))))

(define *side-quest-ids*
  (let loop ((rs *side-quest-rows*) (ids '()))
    (if (null? rs)
        (reverse ids)
        (loop (cdr rs) (cons (table-ref (car rs) 'id) ids)))))
