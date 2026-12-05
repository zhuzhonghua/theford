;;; 支线池 · 守林人：剧情前置 + 三条雾林支线，全玩家操作。
;;; GM 中输入：load quest-pool-forester

(require "acceptance.quest-pool-play")

(define (qpp-forester:steps)
  (append
    (qpp:begin "守林人")
    (qpp:axe)
    (qpp:story-traces)
    qpp:to-grove
    (list (list "walk" "center"))

    (list (list "note" "支线 1/3「雾林的路标」：走进林子读木牌，再回守林人身边交两株草药" "2.6"))
    (qpp:accept "forester" "forester-board")
    (qpp:read-world "watcher-near" "grove:sign")
    (qpp:stock "herb" 2)
    (qpp:give "forester" "forester-board")

    (list (list "note" "支线 2/3「围栏的枝丫」：在雾林里抡斧砍两棵树，背木头回来" "2.6"))
    (qpp:accept "forester" "forester-boughs")
    (qpp:chop 2)
    (qpp:give "forester" "forester-boughs")

    (list (list "note" "支线 3/3「古树下的记号」：去看雾林古树的树根，回来回报见闻" "2.6"))
    (qpp:accept "forester" "forester-old-tree")
    (qpp:read-world "watcher-near" "grove:ancient-tree")
    (qpp:report "forester" "forester-old-tree")

    (list (list "walk" "watcher-near"))
    qpp:to-village-from-grove
    (qpp:side-summary '("forester-board" "forester-boughs" "forester-old-tree"))
    (qpp:done "守林人" 3)))

(define (acceptance:steps) (qpp-forester:steps))
