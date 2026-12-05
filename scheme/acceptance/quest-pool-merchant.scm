;;; 支线池 · 货郎：剧情前置 + 五条对岸支线，全玩家操作。
;;; GM 中输入：load quest-pool-merchant
;;;
;;; 第三幕 beat 打开渡船后，真的穿过三张生成图到集市；草药、矿石在
;;; 村/集市各采一次，木头在集市砍，石头和凝胶补背包，接做交仍走对话。

(require "acceptance.quest-pool-play")

(define (qpp-merchant:steps)
  (append
    (qpp:begin "货郎")
    (qpp:axe)
    (qpp:story-market)
    (qpp:village-to-farshore)
    (list (list "walk" "center"))

    (list (list "note" "支线 1/5「开张的草药」：问清货郎缺什么，四株草药交差" "2.6"))
    (qpp:accept "merchant" "merchant-tea-herb")
    (qpp:talk "merchant")
    (list (list "topic" "quest"))
    (qpp:leave "merchant")
    (qpp:stock "herb" 4)
    (qpp:give "merchant" "merchant-tea-herb")

    (list (list "note" "支线 2/5「货箱的封蜡」：两份凝胶补料后当面交" "2.6"))
    (qpp:accept "merchant" "merchant-wax")
    (qpp:stock "gel" 2)
    (qpp:give "merchant" "merchant-wax")

    (list (list "note" "支线 3/5「新货箱」：在集抡斧砍两棵树，三根木头交差" "2.6"))
    (qpp:accept "merchant" "merchant-crate")
    (qpp:stock "log" 3)
    (qpp:give "merchant" "merchant-crate")

    (list (list "note" "支线 4/5「集市的新招牌」：读集市的木牌，再捡两块矿石" "2.6"))
    (qpp:accept "merchant" "merchant-market-sign")
    (qpp:read-world "watcher-near" "farshore:sign")
    (list (list "walk" "watcher-near"))
    (qpp:ore '("ore-1" "ore-2"))
    (list (list "walk" "watcher-near"))
    (qpp:give "merchant" "merchant-market-sign")

    (list (list "note" "支线 5/5「秤上的压石」：压石补料后交最后一条支线" "2.6"))
    (qpp:accept "merchant" "merchant-weight")
    (qpp:stock "stone" 3)
    (qpp:give "merchant" "merchant-weight")

    (list (list "walk" "watcher-near"))
    (qpp:farshore-to-village)
    (qpp:side-summary '("merchant-tea-herb" "merchant-wax" "merchant-crate"
                        "merchant-market-sign" "merchant-weight"))
    (qpp:done "货郎" 5)))

(define (acceptance:steps) (qpp-merchant:steps))
