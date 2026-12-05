;;; 支线池 · 老王：剧情前置 + 三条铁匠铺支线，全玩家操作。
;;; GM 中输入：load quest-pool-smith
;;;
;;; 从新局开始，捡矿、开箱拿斧、走到阿笋和绞盘旁边问话；支线里砍树、
;;; 打史莱姆取凝胶、去雾林捡矿，最后都回到老王面前用话题接/交。
;;; quest-pool-all 会直接串接这份脚本的步骤。

(require "acceptance.quest-pool-play")

(define (qpp-smith:steps)
  (append
    (qpp:begin "老王")
    (qpp:story-ore)
    (qpp:axe)
    (qpp:story-ferry)
    (list (list "assert-map" "village"))

    (list (list "note" "支线 1/3「炉边的柴」：接下后砍一棵树，两根木头交差" "2.4"))
    qpp:to-smithy
    (qpp:accept "smith" "smith-firewood")
    qpp:to-village-from-smithy
    (qpp:chop 1)
    qpp:to-smithy
    (qpp:give "smith" "smith-firewood")
    qpp:to-village-from-smithy

    (list (list "note" "支线 2/3「淬火的水」：滩上两只史莱姆，抡斧打到掉凝胶" "2.6"))
    qpp:to-smithy
    (qpp:accept "smith" "smith-quench")
    qpp:to-village-from-smithy
    (list (list "walk" "riverbank"))
    (qpp:kill-slimes)
    (list (list "assert-bag" "item/material/gel" "2"))
    qpp:to-smithy
    (qpp:give "smith" "smith-quench")
    qpp:to-village-from-smithy

    (list (list "note" "支线 3/3「石碑上的铆钉」：先看渡口石碑，村里的矿捡完了去雾林捡" "2.6"))
    qpp:to-smithy
    (qpp:accept "smith" "smith-stele")
    qpp:to-village-from-smithy
    (qpp:read-world "riverbank" "ferry-stele")
    qpp:to-grove
    (list (list "walk" "center"))
    (qpp:ore '("ore-1"))
    qpp:to-village-from-grove
    qpp:to-smithy
    (qpp:give "smith" "smith-stele")
    qpp:to-village-from-smithy

    (qpp:side-summary '("smith-firewood" "smith-quench" "smith-stele"))
    (qpp:done "老王" 3)))

(define (acceptance:steps) (qpp-smith:steps))
