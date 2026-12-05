;;; 支线池 · 老渡工：四条旧渡口支线，全玩家操作。
;;; GM 中输入：load quest-pool-ferryman
;;;
;;; 走三张生成图到旧渡口，在渡工身边接任务；砍树、读水位木牌、看老树，
;;; 石头与凝胶这类没有/不够的产出只用 GM 补背包。

(require "acceptance.quest-pool-play")

(define (qpp-ferryman:steps)
  (append
    (qpp:begin "老渡工")
    (qpp:axe)
    (qpp:village-to-oldford)
    (list (list "walk" "center"))

    (list (list "note" "支线 1/4「守夜的柴」：在旧渡口砍一棵树，两根木头交给渡工" "2.6"))
    (qpp:accept "ferryman" "ferryman-firewood")
    (qpp:stock "log" 2)
    (qpp:give "ferryman" "ferryman-firewood")

    (list (list "note" "支线 2/4「水位木牌」：先读旧渡口的木牌，再交两块压石" "2.6"))
    (qpp:accept "ferryman" "ferryman-tide")
    (qpp:read-world "watcher-near" "oldford:sign")
    (qpp:stock "stone" 2)
    (qpp:give "ferryman" "ferryman-tide")

    (list (list "note" "支线 3/4「灯里的油」：码头灯要两份凝胶，补料后在原地交差" "2.6"))
    (qpp:accept "ferryman" "ferryman-lantern")
    (qpp:stock "gel" 2)
    (qpp:give "ferryman" "ferryman-lantern")

    (list (list "note" "支线 4/4「漂来的木根」：去看老树根，回来把水线告诉渡工" "2.6"))
    (qpp:accept "ferryman" "ferryman-driftwood")
    (qpp:read-world "watcher-near" "oldford:ancient-tree")
    (qpp:report "ferryman" "ferryman-driftwood")

    (list (list "walk" "watcher-near"))
    (qpp:oldford-to-village)
    (qpp:side-summary '("ferryman-firewood" "ferryman-tide"
                        "ferryman-lantern" "ferryman-driftwood"))
    (qpp:done "老渡工" 4)))

(define (acceptance:steps) (qpp-ferryman:steps))
