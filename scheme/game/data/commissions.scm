;; commissions.scm — the notice board's repeating work (data only).
;;
;; The board offers a few commissions per game day. Which ones is derived from
;; the day number and this list's order, so the rotation needs no state and the
;; same day always shows the same work; accepting or claiming is the only thing
;; stored (commission.scm owns that).
;;
;; A pool row is a table of:
;;   id      stable symbol the panel / save / acceptance scripts use
;;   title   short name on the board
;;   desc    one line of flavour, written as if the villagers posted it
;;   type    bag item type handed in
;;   need    how many
;;   xp      experience reward
;;   items   optional (type count) table or list of them
;;
;; Adding a commission is one row here: the board, the journal entry and the
;; reward all come from the same data. `*commission-offer-count*` is how many
;; of the pool are posted each day.

(require "game.util")

(define *commission-offer-count* 3)

(define *commission-pool*
  (list
    ;; index 0
    (table
      (id = 'log-stack)
      (title = "客栈的柴火")
      (desc = "张掌柜的灶台快断火了，收两根木头。")
      (type = "item/material/log")
      (need = 2)
      (xp = 15))
    ;; index 1
    (table
      (id = 'herb-run)
      (title = "药摊跑腿")
      (desc = "陈婆要几株新鲜草药，晒干了配药。")
      (type = "item/material/herb")
      (need = 3)
      (xp = 15)
      (items = (table (type = "item/food/meat") (count = 1))))
    ;; index 2
    (table
      (id = 'gel-order)
      (title = "药臼的凝胶")
      (desc = "调药膏缺凝胶，河滩上的东西会掉。")
      (type = "item/material/gel")
      (need = 2)
      (xp = 20))
    ;; index 3
    (table
      (id = 'quiet-hunt)
      (title = "清一清雾林")
      (desc = "雾林里的小东西太多了，收三块凝胶当凭据。")
      (type = "item/material/gel")
      (need = 3)
      (xp = 25))
    ;; index 4
    (table
      (id = 'ore-haul)
      (title = "矿料补给")
      (desc = "铁匠炉子缺料，收三块铁矿石。")
      (type = "item/material/ore")
      (need = 3)
      (xp = 15))
    ;; index 5
    (table
      (id = 'big-order)
      (title = "大单矿料")
      (desc = "对岸集市要一批矿料，五块铁矿石，价钱好说。")
      (type = "item/material/ore")
      (need = 5)
      (xp = 25)
      (items = (table (type = "item/medicine/salve") (count = 1))))))
