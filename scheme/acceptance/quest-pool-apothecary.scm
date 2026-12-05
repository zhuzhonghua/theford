;;; 支线池 · 陈婆：剧情前置 + 三条药铺支线，全玩家操作。
;;; GM 中输入：load quest-pool-apothecary

(require "acceptance.quest-pool-play")

(define (qpp-apothecary:steps)
  (append
    (qpp:begin "陈婆")
    (qpp:axe)
    (qpp:story-herbs)

    (list (list "note" "支线 1/3「雨季的药草」：先问清楚，再把村里剩的一株和备用药草交上" "2.6"))
    (qpp:accept "apothecary" "apothecary-rainherb")
    (qpp:talk "apothecary")
    (list (list "topic" "quest"))
    (qpp:leave "apothecary")
    (list (list "walk" "herb-6") (list "wait" "0.5"))
    (qpp:stock "herb" 3)
    (qpp:give "apothecary" "apothecary-rainherb")

    (list (list "note" "支线 2/3「药臼的垫石」：石头没有自然产出点，GM 只补背包，交差仍走话题" "2.6"))
    (qpp:accept "apothecary" "apothecary-bowl")
    (qpp:stock "stone" 2)
    (qpp:give "apothecary" "apothecary-bowl")

    (list (list "note" "支线 3/3「外敷的凉意」：去河边打一只史莱姆取凝胶" "2.6"))
    (qpp:accept "apothecary" "apothecary-gel")
    (list (list "walk" "riverbank"))
    (qpp:kill-slime)
    (list (list "assert-bag" "item/material/gel" "1"))
    (qpp:give "apothecary" "apothecary-gel")

    (qpp:side-summary '("apothecary-rainherb" "apothecary-bowl" "apothecary-gel"))
    (qpp:done "陈婆" 3)))

(define (acceptance:steps) (qpp-apothecary:steps))
