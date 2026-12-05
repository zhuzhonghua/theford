;;; 方向 3 委托板验收：每日委托（接取 → 攒物 → 领取）+ 跨天 + 存档往返。
;;; GM 中输入：load commission
;;;
;;; 委托板是村里的交互物件（fixture/board），E 打开面板。第一天固定轮换
;;; ore-haul / quiet-hunt / gel-order（由 data/commissions.scm 的池顺序与日期
;;; 推导，同一天可重放）。断言都读面板行与真实的背包/经验，所以「面板显示
;;; 能领但 Scheme 没扣物」「领完还能再领」都会当场失败。

(define (acceptance:steps)
  (list
    (list "note" "委托板：每天三条委托；接取后攒够物品再领取，状态随存档往返" "2.6")
    (list "delete-save")
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "place" "village" "village:board-stand")
    (list "assert-map" "village")
    (list "assert-near-entity" "board:village" "48")
    (list "press" "E")
    (list "wait" "0.5")
    (list "assert-board" "open")
    (list "assert-commission-rows" "3")
    (list "assert-commission" "ore-haul" "offer")
    (list "assert-commission" "quiet-hunt" "offer")
    (list "assert-commission" "gel-order" "offer")

    (list "note" "接取矿料委托：还没凑够矿石时领取会被拒，状态与经验都不变" "2.6")
    (list "commission" "ore-haul" "accept")
    (list "assert-commission" "ore-haul" "accepted")
    (list "commission" "ore-haul" "claim")
    (list "assert-commission" "ore-haul" "accepted")
    (list "assert-log" "领取失败")
    (list "assert-xp" "0")

    (list "note" "GM 塞 3 块矿石：状态变 ready，领取后扣物品、加经验" "2.6")
    (list "gm" "give ore 3")
    (list "wait" "0.5")
    (list "assert-commission" "ore-haul" "ready")
    (list "commission" "ore-haul" "claim")
    (list "assert-commission" "ore-haul" "claimed")
    (list "assert-xp" "15")
    (list "assert-bag" "item/material/ore" "0")
    (list "assert-log" "领取：矿料补给")

    (list "note" "接错单可以放弃：委托回到板上，不会被永远占住" "2.4")
    (list "commission" "quiet-hunt" "accept")
    (list "assert-commission" "quiet-hunt" "accepted")
    (list "commission" "quiet-hunt" "drop")
    (list "assert-commission" "quiet-hunt" "offer")

    (list "note" "再接一单（凝胶），留着验证跨天保留与存档" "2.2")
    (list "commission" "gel-order" "accept")
    (list "assert-commission" "gel-order" "accepted")
    (list "press" "E")
    (list "assert-board" "closed")

    (list "note" "快存后跳到第二天：已接的委托仍在板上，当天轮换已换新" "2.8")
    (list "press" "F5")
    (list "gm" "time +1500")
    (list "press" "E")
    (list "wait" "0.5")
    (list "assert-board" "open")
    (list "assert-commission" "gel-order" "accepted")
    (list "assert-commission" "herb-run" "offer")

    (list "note" "第二天的凝胶委托也能领取：经验累加，凝胶扣光" "2.4")
    (list "gm" "give gel 2")
    (list "wait" "0.5")
    (list "commission" "gel-order" "claim")
    (list "assert-xp" "35")
    (list "assert-bag" "item/material/gel" "0")
    (list "press" "F5")
    (list "press" "E")

    (list "note" "热重载清空，读档把委托状态与经验一起找回" "2.6")
    (list "gm" "reload")
    (list "assert-xp" "0")
    (list "press" "F9")
    (list "wait" "0.5")
    (list "assert-xp" "35")
    (list "press" "E")
    (list "wait" "0.5")
    (list "assert-board" "open")
    (list "assert-commission" "gel-order" "claimed")
    (list "press" "E")

    (list "delete-save")
    (list "gm" "speed 1")
    (list "note" "验收完成：接取、拒绝、领取、跨天保留与存档往返全部通过" "2.0")))
