;; quests.scm — quest definitions (data only): objectives + stages + rewards.
;;
;; *quest-order* decides HUD/log order and is the list of quests the engine
;; tracks. Every quest id below must appear in it.
;;
;; A quest is a table of:
;;   title        display name
;;   giver        npc id who gives the quest
;;   start        stage number the quest starts at
;;   pack-item    what the tracked objective is called in prompt text
;;   accept-text  player line used when accepting the quest
;;   give-text    player line used when handing items in
;;   objective-order  objective ids in HUD order
;;   objectives   (id -> table of text/kind/type/need)
;;                kind = count (deliver items) | talk (talk to giver) |
;;                       target (interact with a world object)
;;   stages       (n -> stage table) ordered progression steps
;;   hints        verdict status -> LLM steering line
;;   reasons      verdict key -> mechanism trace text ({n}/{delivered}/{need})
;;
;; Each stage is a table of:
;;   state        state symbol the engine switches to (not-offered/accepted/completed)
;;   greet        npc greeting line in this stage
;;   quest-text   HUD quest description (may use {delivered}/{carried}/{need})
;;   topics       topic menu for this stage ((key . label) ...)
;;   say          scripted line when the stage is entered
;;   say-reject   scripted line when the stage refuses the player
;;   objective    objective id tracked in this stage
;;   take         (type count) items removed from the player on entry
;;   reward       (xp n items (type count)) granted on entry
;;   complete     #t when this stage finishes the quest
;;   on-accept / on-give-complete / on-talk-complete / on-target-complete
;;                next stage number when that intent finishes
;;
;; Topic menus stay ordered alists on purpose: the HUD renders them in data
;; order, and hash tables have no order. They start from the shared
;; *default-topics* (data/dialogue.scm) and append the stage's own entries.
;;
;; The engine in quest.scm reads this data; adding a quest needs no code.
;;
;; Data DSL: `table` (util.scm).

(require "game.util")
(require "game.data.dialogue")
(require "game.data.quest-templates")


;; Topic menus are the same three shapes in every quest stage; one factory
;; each keeps the data from repeating the append boilerplate.
(define (topics-offer) (append *default-topics* '((quest . "接任务"))))
(define (topics-quest label) (append *default-topics* (list (cons 'quest label))))
(define (topics-give label) (append *default-topics* (list (cons 'give label))))

(define *quest-order*
  (append '(smith-ore apothecary-herbs clues ferry forester-traces axun-nails market-supply)
          *side-quest-ids*))

;; Plot-critical chains stay hand-written here. The pool rows in
;; data/quest-templates.scm are expanded into the same shape below, so the
;; engine, save slots and J log need one single quest table.
(define *story-quests*
  (table
    (smith-ore
      (title = "老王的铁矿石")
      (giver = 'smith)
      (start = 10)
      (pack-item = "铁矿石")
      (accept-text = "我想接下你的任务。")
      (give-text = "给你，矿石都在这儿。")
      (objective-order = '(ore))
      (hints = (table
                 (accepted = "老王的请求得到了满足，简短回应，语气高兴。")
                 (rejected = "老王必须拒绝，例如：不行，你还没接这活儿呢。")
                 (ignored = "只是闲聊，老王正常回应即可。")))
      (reasons = (table
                   (accept-ok = "玩家接受了任务")
                   (accept-dup = "任务已经接过")
                   (accept-done = "任务早已完成")
                   (give-empty = "玩家背上没有矿石")
                   (give-not-accepted = "任务还没接，不能收矿石")
                   (give-done = "任务已完成")
                   (give-partial = "收下 {n} 块矿石（{delivered} / {need}）")
                   (idle = "闲聊，不动状态")))
      (objectives = (table
                      (ore
                        (text = "铁矿石")
                        (kind = 'count)
                        (type = "item/material/ore")
                        (need = 3))))
      (stages = (table
                  (10
                    (state = 'not-offered)
                    (greet = "老王：来了？坐。炉火不等人，有什么话快说。")
                    (quest-text = "任务：未接（找铁匠老王聊聊）")
                    (say-reject = "活儿还没接呢，先把矿石找来再说。")
                    (on-accept = 20)
                    (topics = (topics-offer)))
                  (20
                    (state = 'accepted)
                    (greet = "老王：矿石找着了没？河边滩上冲下来的石头里看好料。")
                    (quest-text = "任务：给老王找铁矿石（已交 {delivered} / {need}，背上还有 {carried} 块）")
                    (objective = 'ore)
                    (say-reject = "这可不行，先把矿石找来。")
                    (topics-carry = (topics-give "交矿石（背上 {carried} 块）"))
                    (topics-empty = (topics-quest "聊聊进度"))
                    (say = "好嘞！三块铁矿石，河边滩上冲下来的石头里看好料。找着了拿来我这儿。")
                    (on-give-complete = 100))
                  (100
                    (state = 'completed)
                    (greet = "老王：哈哈，成事之人。到屋里坐，我去给你拿剑。")
                    (quest-text = "任务：完成！老王送了你一把铁剑。")
                    (say-reject = "矿石早收齐了，剑不是已经给你了吗？")
                    (topics = *default-topics*)
                    (say = "得了！矿石齐了，剑也成了。给你——往后就是渡口村的人了。")
                    (take = (table
                              (type = "item/material/ore")
                              (count = 3)))
                    (reward = (table
                                (xp = 30)
                                (items = (table
                                           (type = "item/weapon/iron-sword")
                                           (count = 1)))))
                    (complete = #t)))))

    (apothecary-herbs
      (title = "陈婆的草药")
      (giver = 'apothecary)
      (start = 10)
      (pack-item = "草药")
      (accept-text = "陈婆，你慢慢说，我去给你找。")
      (give-text = "陈婆，草药我采回来了。")
      (objective-order = '(ask herb))
      (hints = (table
                 (accepted = "陈婆的托付有了着落，简短回应，语气温和。")
                 (rejected = "陈婆必须拒绝，例如：哎，这事你还没答应呢。")
                 (ignored = "只是闲聊，陈婆正常回应即可。")))
      (reasons = (table
                   (accept-ok = "玩家答应帮陈婆采药")
                   (accept-dup = "采药的事已经答应过了")
                   (accept-done = "草药早就交齐了")
                   (talk-progress = "问清了陈婆要什么草药")
                   (target-progress = "查看了陈婆说的药圃")
                   (give-empty = "玩家背上没有草药")
                   (give-not-accepted = "还没答应陈婆，不能收草药")
                   (give-done = "草药已经交齐")
                   (give-partial = "收下 {n} 株草药（{delivered} / {need}）")
                   (idle = "闲聊，不动状态")))
      (objectives = (table
                      (ask
                        (text = "问问陈婆的难处")
                        (kind = 'talk)
                        (need = 1))
                      (herb
                        (text = "草药")
                        (kind = 'count)
                        (type = "item/material/herb")
                        (need = 5))))
      (stages = (table
                  (10
                    (state = 'not-offered)
                    (greet = "陈婆：外乡人，别急着走。我这腿脚啊，越发不中用了。")
                    (quest-text = "任务：未接（找陈婆聊聊）")
                    (say-reject = "咳，这事你还没答应呢。")
                    (on-accept = 20)
                    (topics = (topics-offer)))
                  (20
                    (state = 'accepted)
                    (greet = "陈婆：菜地边上那几丛绿叶子，就是我要的草药。")
                    (quest-text = "任务：帮陈婆采药（先问问她要什么）")
                    (objective = 'ask)
                    (say-reject = "先听我把话说完呀。")
                    (topics-empty = (topics-quest "问问采药的事"))
                    (say = "渡船一断，药铺的供货也断了。我那几味草药，还得去菜地边自己采。你要是顺路，帮我问问清楚？")
                    (on-talk-complete = 30))
                  (30
                    (state = 'accepted)
                    (greet = "陈婆：菜地边上那几丛绿叶子，采五株就够我熬几副药了。")
                    (quest-text = "任务：帮陈婆采草药（已交 {delivered} / {need}，背上还有 {carried} 株）")
                    (objective = 'herb)
                    (say-reject = "草药还没采齐呢，别急着交差。")
                    (topics-carry = (topics-give "交草药（背上 {carried} 株）"))
                    (topics-empty = (topics-quest "聊聊进度"))
                    (say = "就是菜地边那几丛，五株足够。河边潮气重，别踩滑了。")
                    (on-give-complete = 100))
                  (100
                    (state = 'completed)
                    (greet = "陈婆：药熬上了，你这孩子，比我家那小子还贴心。")
                    (quest-text = "任务：完成！陈婆留了你两份干粮和一瓶药膏。")
                    (say-reject = "草药早收下了，快去忙你的吧。")
                    (topics = *default-topics*)
                    (say = "好，好。这几份干粮你带着，路上垫垫肚子；这瓶药膏敷伤口管用。")
                    (reward = (table
                                (xp = 20)
                                (items = (list
                                           (table (type = "item/food/meat") (count = 2))
                                           (table (type = "item/medicine/salve") (count = 1))))))
                    (complete = #t)))))

    ;; ---- Act 2: 谁剪的（张掌柜）----------------------------------------------
    (clues
      (title = "谁剪断了缆绳")
      (giver = 'innkeeper)
      (start = 10)
      (pack-item = "线索")
      (accept-text = "我帮你问问河滩上到底出了什么事。")
      (give-text = "河滩的痕迹我都看过了。")
      (objective-order = '(ask mud rope))
      (hints = (table
                 (accepted = "张掌柜的线索有了着落，简短回应。")
                 (rejected = "张掌柜必须拒绝，例如：这事你还没答应帮忙呢。")
                 (ignored = "只是闲聊，张掌柜正常回应即可。")))
      (reasons = (table
                   (accept-ok = "玩家答应帮张掌柜打听渡船的事")
                   (accept-dup = "这事已经答应过了")
                   (accept-done = "线索已经查清了")
                   (talk-progress = "问清了客人过不来的原委")
                   (target-progress = "查看过河滩上的痕迹")
                   (idle = "闲聊，不动状态")))
      (objectives = (table
                      (ask
                        (text = "问问张掌柜客人为何过不来")
                        (kind = 'talk)
                        (need = 1))
                      (mud
                        (text = "查看河滩泥印")
                        (kind = 'target)
                        (target = "river-mud")
                        (need = 1))
                      (rope
                        (text = "查看断口整齐的缆绳")
                        (kind = 'target)
                        (target = "rope-end")
                        (need = 1))))
      (stages = (table
                  (10
                    (state = 'not-offered)
                    (greet = "张掌柜：客官住店？唉，渡船一断，屋里空了一半。")
                    (quest-text = "任务：未接（找张掌柜打听渡船的事）")
                    (say-reject = "这事你还没答应帮忙呢。")
                    (on-accept = 20)
                    (topics = (topics-offer)))
                  (20
                    (state = 'accepted)
                    (greet = "张掌柜：河滩上留有痕迹，你去瞧瞧，兴许能看出点门道。")
                    (quest-text = "任务：查查渡船断缆（先问清张掌柜的难处）")
                    (objective = 'ask)
                    (say-reject = "先听我把话说完呀。")
                    (topics-empty = (topics-quest "问问渡船的事"))
                    (say = "三天前夜里，河滩上有水声，可第二天谁都没见人。客人们过不来，我这店的灯火都省着点。")
                    (on-talk-complete = 30))
                  (30
                    (state = 'accepted)
                    (greet = "张掌柜：滩上的泥印还在，去看看吧。")
                    (quest-text = "任务：查看河滩泥印")
                    (objective = 'mud)
                    (say-reject = "泥印还没看呢。")
                    (topics-empty = (topics-quest "聊聊线索"))
                    (say = "河滩上有半串泥印，从水里上来，又折回村里。")
                    (on-target-complete = 40))
                  (40
                    (state = 'accepted)
                    (greet = "张掌柜：缆绳断口就在滩边那截木桩上。")
                    (quest-text = "任务：查看断口整齐的缆绳")
                    (objective = 'rope)
                    (say-reject = "缆绳的断口还没瞧清楚呢。")
                    (topics-empty = (topics-quest "聊聊线索"))
                    (say = "断口齐得不像磨断的，是有人用刀割的。")
                    (on-target-complete = 100))
                  (100
                    (state = 'completed)
                    (greet = "张掌柜：原来如此。那孩子……唉，去问问老王吧。")
                    (quest-text = "任务：完成！ clues 齐了，去问老王修船。")
                    (say-reject = "线索都查清了，快去忙吧。")
                    (topics = *default-topics*)
                    (say = "泥印、断缆，还有村口那孩子躲闪的样子——你心里大概有数了。去跟老王合计合计怎么修船吧。")
                    (reward = (table (xp = 40)))
                    (complete = #t)))))

    ;; ---- Act 3: 重开渡河（老王）----------------------------------------------
    (ferry
      (title = "重开渡船")
      (giver = 'smith)
      (start = 10)
      (pack-item = "缆绳")
      (accept-text = "交给我吧，我去跟阿笋谈谈。")
      (give-text = "缆绳接好了。")
      (objective-order = '(confront wire))
      (hints = (table
                 (accepted = "老王的渡船有了希望，简短回应。")
                 (rejected = "老王必须拒绝，例如：这事还没托付你呢。")
                 (ignored = "只是闲聊，老王正常回应即可。")))
      (reasons = (table
                   (accept-ok = "玩家答应帮忙重开渡船")
                   (accept-dup = "修船的事已经答应过了")
                   (accept-done = "渡船已经重开")
                   (target-progress = "渡船又近了一步")
                   (idle = "闲聊，不动状态")))
      (objectives = (table
                      (confront
                        (text = "找阿笋问明缘由")
                        (kind = 'target)
                        (target = "axun")
                        (need = 1))
                      (wire
                        (text = "接好绞盘上的缆绳")
                        (kind = 'target)
                        (target = "winch")
                        (need = 1))))
      (stages = (table
                  (10
                    (state = 'not-offered)
                    (greet = "老王：哼，缆绳的事查清楚了？那船总不能一直搁着。")
                    (quest-text = "任务：未接（找老王修船）")
                    (say-reject = "修船的事你还没答应帮忙呢。")
                    (on-accept = 20)
                    (topics = (topics-offer)))
                  (20
                    (state = 'accepted)
                    (greet = "老王：先去问问阿笋，那孩子心里有结。别吓着他。")
                    (quest-text = "任务：找阿笋问明缘由")
                    (objective = 'confront)
                    (say-reject = "先去跟阿笋说说话。")
                    (topics-empty = (topics-quest "聊聊修船"))
                    (say = "他那船是他爹留下的。剪缆绳，怕的是有人把船拖走。你去听听他怎么说。")
                    (on-target-complete = 30))
                  (30
                    (state = 'accepted)
                    (greet = "老王：绞盘在滩边，缆绳我留了一截。去接上吧。")
                    (quest-text = "任务：接好绞盘上的缆绳")
                    (objective = 'wire)
                    (say-reject = "缆绳还没接呢。")
                    (topics-empty = (topics-quest "聊聊修船"))
                    (say = "船还是那条船。修好了，谁也拖不走。")
                    (on-target-complete = 100))
                  (100
                    (state = 'completed)
                    (greet = "老王：第一班渡船明早就开。你那封信，也该送到了。")
                    (quest-text = "任务：完成！渡船重开，信送到了对岸。")
                    (say-reject = "渡船都开了，快去忙你的吧。")
                    (topics = *default-topics*)
                    (say = "得嘞，缆绳接好了。明早头一班渡船，我亲自撑。")
                    (reward = (table (xp = 50)))
                    (complete = #t)))))

    ;; ---- 方向 3 内容批 6：村里的最短支线（阿笋）--------------------------------
    ;; 铺量做到"加一行数据就多一条可查看的支线"：单一 count 目标、复用已有的
    ;; 铁矿石掉落点，无需新地图/实体/代码。阿笋原先没有任务，这条让他也出现在
    ;; J 任务日志的列表里。
    (axun-nails
      (title = "阿笋的小忙")
      (giver = 'axun)
      (start = 10)
      (pack-item = "铁矿石")
      (accept-text = "顺路的事，我去捡两块铁矿石。")
      (give-text = "矿石给你，剩下的我自己来。")
      (objective-order = '(nails))
      (hints = (table
                 (accepted = "阿笋的托付有了着落，简短回应，语气比平时松一点。")
                 (rejected = "阿笋必须拒绝，例如：这事你还没答应呢。")
                 (ignored = "只是闲聊，阿笋照旧含糊其辞即可。")))
      (reasons = (table
                   (accept-ok = "玩家答应帮阿笋捡铁矿石")
                   (accept-dup = "这事已经答应过了")
                   (accept-done = "矿石早就交齐了")
                   (give-empty = "玩家背上没有铁矿石")
                   (give-not-accepted = "还没答应阿笋，不能交矿石")
                   (give-done = "矿石的事已经办完了")
                   (give-partial = "收下 {n} 块铁矿石（{delivered} / {need}）")
                   (idle = "闲聊，不动状态")))
      (objectives = (table
                      (nails
                        (text = "铁矿石")
                        (kind = 'count)
                        (type = "item/material/ore")
                        (need = 2))))
      (stages = (table
                  (10
                    (state = 'not-offered)
                    (greet = "阿笋：……（攥着那截旧绳头，往旁边挪了半步）")
                    (quest-text = "任务：未接（找阿笋聊聊）")
                    (say-reject = "我还不认得你，别说这个。")
                    (on-accept = 20)
                    (topics = (topics-offer)))
                  (20
                    (state = 'accepted)
                    (greet = "阿笋：滩上冲下来的铁矿石，捡两块给我，我想换点东西。")
                    (quest-text = "任务：给阿笋捡铁矿石（已交 {delivered} / {need}，背上还有 {carried} 块）")
                    (objective = 'nails)
                    (say-reject = "矿石还没找齐呢。")
                    (topics-carry = (topics-give "交铁矿石（背上 {carried} 块）"))
                    (topics-empty = (topics-quest "聊聊这事"))
                    (say = "就是滩上冲下来的那种石头，两块就够。你要是顺路，帮我捡捡。")
                    (on-give-complete = 100))
                  (100
                    (state = 'completed)
                    (greet = "阿笋：东西我拿到了。谢谢你，真的。")
                    (quest-text = "任务：完成！阿笋的小忙帮完了。")
                    (say-reject = "这事早办完了，快去忙你的吧。")
                    (topics = *default-topics*)
                    (say = "得、得嘞……矿石我收下了。这干粮你带着，路上吃。")
                    (reward = (table
                                (xp = 25)
                                (items = (table
                                           (type = "item/food/meat")
                                           (count = 1)))))
                    (complete = #t)))))

    ;; ---- 方向 3 对岸批：新地图上的支线（货郎）----------------------------------
    ;; 剧情三幕把信送到对岸，但此前对岸只是一句旁白。渡船重开后能真的过河，
    ;; 河对岸集市有了住民和第一条订单：问话 → 采三株草药 → xp 45 + 干粮/药膏。
    ;; 草药回到渡口村陈婆的药圃采，正好接上"渡船断了对岸药铺供货"的剧情。
    (market-supply
      (title = "对岸的药草订单")
      (giver = 'merchant)
      (start = 10)
      (pack-item = "草药")
      (accept-text = "这趟货我接了，草药我给你采。")
      (give-text = "草药带来了，你点点数。")
      (objective-order = '(ask herb))
      (hints = (table
                 (accepted = "货郎的订单有了着落，简短回应，语气爽快。")
                 (rejected = "货郎必须拒绝，例如：这事你还没答应呢。")
                 (ignored = "只是闲聊，货郎正常回应即可。")))
      (reasons = (table
                   (accept-ok = "玩家答应帮货郎找草药")
                   (accept-dup = "这事已经答应过了")
                   (accept-done = "草药早就交齐了")
                   (talk-progress = "问清了货郎要什么")
                   (give-empty = "玩家背上没有草药")
                   (give-not-accepted = "还没答应货郎，不能交草药")
                   (give-done = "草药的事已经办完了")
                   (give-partial = "收下 {n} 株草药（{delivered} / {need}）")
                   (idle = "闲聊，不动状态")))
      (objectives = (table
                      (ask
                        (text = "问问货郎要什么")
                        (kind = 'talk)
                        (need = 1))
                      (herb
                        (text = "草药")
                        (kind = 'count)
                        (type = "item/material/herb")
                        (need = 3))))
      (stages = (table
                  (10
                    (state = 'not-offered)
                    (greet = "货郎：新来的？渡船一通，头一批货就摆出来了。")
                    (quest-text = "任务：未接（找对岸货郎聊聊）")
                    (say-reject = "货还没点清，这事你先别应。")
                    (on-accept = 20)
                    (topics = (topics-offer)))
                  (20
                    (state = 'accepted)
                    (greet = "货郎：对岸药铺缺三株草药，你能弄到吗？")
                    (quest-text = "任务：问问货郎要什么")
                    (objective = 'ask)
                    (say-reject = "先听我把话说完呀。")
                    (topics-empty = (topics-quest "问问药草的事"))
                    (say = "渡口那边陈婆晒的草药最好。三株就够，我想先把药铺的货架填满。")
                    (on-talk-complete = 30))
                  (30
                    (state = 'accepted)
                    (greet = "货郎：三株草药，记着，别少了我。")
                    (quest-text = "任务：给货郎找草药（已交 {delivered} / {need}，背上还有 {carried} 株）")
                    (objective = 'herb)
                    (say-reject = "草药还没找齐呢。")
                    (topics-carry = (topics-give "交草药（背上 {carried} 株）"))
                    (topics-empty = (topics-quest "聊聊订单"))
                    (say = "就是陈婆菜地边那种绿叶子，三株够我开张了。")
                    (on-give-complete = 100))
                  (100
                    (state = 'completed)
                    (greet = "货郎：货齐了！这趟多亏你。")
                    (quest-text = "任务：完成！对岸集市有了第一批草药。")
                    (say-reject = "订单早交齐了，快去忙你的吧。")
                    (topics = *default-topics*)
                    (say = "好嘞，草药收下了。这几份干粮你带着，药膏也拿一瓶——河对岸路不近。")
                    (reward = (table
                                (xp = 45)
                                (items = (list
                                           (table (type = "item/food/meat") (count = 2))
                                           (table (type = "item/medicine/salve") (count = 1))))))
                    (complete = #t)))))

    ;; ---- 方向 3 内容批 5：生成图上的支线（守林人）--------------------------------
    ;; 把程序化地图的守林人与林间木牌接进任务循环：问话 → 读木牌 → 捡两块矿石
    ;; 交差。目标 id 用生成图给出的稳定名字（见 mapgen.scm 的 sign 锚点），
    ;; 不依赖种子算出来的像素坐标。
    (forester-traces
      (title = "雾林的旧缆绳")
      (giver = 'forester)
      (start = 10)
      (pack-item = "矿石")
      (accept-text = "我跟你去林子里看看。")
      (give-text = "这两块矿石，你拿去修围栏吧。")
      (objective-order = '(ask sign ore))
      (hints = (table
                 (accepted = "守林人的托付有了着落，简短回应，语气放缓。")
                 (rejected = "守林人必须拒绝，例如：这事你还没答应呢。")
                 (ignored = "只是闲聊，守林人正常回应即可。")))
      (reasons = (table
                   (accept-ok = "玩家答应帮守林人查旧缆绳")
                   (accept-dup = "这事已经答应过了")
                   (accept-done = "旧缆绳的事已经查完")
                   (talk-progress = "问清了雾里那晚的事")
                   (target-progress = "看过林间木牌")
                   (give-empty = "玩家背上没有矿石")
                   (give-not-accepted = "还没答应守林人，不能交矿石")
                   (give-done = "矿石早就交齐了")
                   (give-partial = "收下 {n} 块矿石（{delivered} / {need}）")
                   (idle = "闲聊，不动状态")))
      (objectives = (table
                      (ask
                        (text = "问问守林人雾里旧缆绳的事")
                        (kind = 'talk)
                        (need = 1))
                      (sign
                        (text = "查看林间木牌")
                        (kind = 'target)
                        (target = "grove:sign")
                        (need = 1))
                      (ore
                        (text = "铁矿石")
                        (kind = 'count)
                        (type = "item/material/ore")
                        (need = 2))))
      (stages = (table
                  (10
                    (state = 'not-offered)
                    (greet = "守林人：雾里有雾里的规矩，生人别往深处走。")
                    (quest-text = "任务：未接（去雾林小径找守林人）")
                    (say-reject = "我还不认得你，这些事先别问。")
                    (on-accept = 20)
                    (topics = (topics-offer)))
                  (20
                    (state = 'accepted)
                    (greet = "守林人：水急，雾深，夜里别靠近河滩。你要问什么？")
                    (quest-text = "任务：问问守林人雾里旧缆绳的事")
                    (objective = 'ask)
                    (say-reject = "先听我把话说完。")
                    (topics-empty = (topics-quest "问问旧缆绳"))
                    (say = "三天前那晚雾特别大，河滩上有响动。你要是真想知道，先去林子里把木牌上的字看清楚。")
                    (on-talk-complete = 30))
                  (30
                    (state = 'accepted)
                    (greet = "守林人：木牌就在林子中间，字不多，自己去看。")
                    (quest-text = "任务：查看林间木牌")
                    (objective = 'sign)
                    (say-reject = "木牌还没看呢。")
                    (topics-empty = (topics-quest "聊聊木牌"))
                    (say = "看完木牌，你就知道这小径通到哪儿了。")
                    (on-target-complete = 40))
                  (40
                    (state = 'accepted)
                    (greet = "守林人：林子里冲下来的矿石，捡两块给我修围栏。")
                    (quest-text = "任务：给守林人找矿石（已交 {delivered} / {need}，背上还有 {carried} 块）")
                    (objective = 'ore)
                    (say-reject = "矿石还没找齐呢。")
                    (topics-carry = (topics-give "交矿石（背上 {carried} 块）"))
                    (topics-empty = (topics-quest "聊聊进度"))
                    (say = "围栏塌了半边，鹿总要闯进来。两块矿石就够。")
                    (on-give-complete = 100))
                  (100
                    (state = 'completed)
                    (greet = "守林人：围栏修好了。雾散的时候，看看河对岸。")
                    (quest-text = "任务：完成！雾林的旧缆绳有了下落。")
                    (say-reject = "旧缆绳的事已经查完了，快去忙你的吧。")
                    (topics = *default-topics*)
                    (say = "得嘞，矿石收下了。这干粮你带着，林子里路长。")
                    (reward = (table
                                (xp = 35)
                                (items = (table
                                           (type = "item/food/meat")
                                           (count = 1)))))
                    (complete = #t)))))))

(define *quests*
  (quest-pool:merge *story-quests* *side-quest-rows*))
