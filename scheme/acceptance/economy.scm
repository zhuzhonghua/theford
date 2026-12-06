;; economy.scm — 统一经济（货摊买卖 + 熟识度折扣 + 无套利 + 存档）。
;;
;; 验证的是确定性部分：价格由物品基准价和熟识度档位推导、面板画出 Scheme
;; 的货单、买卖检查钱与背包、失败不改状态、钱袋进存档、买→做→卖永远不赚钱，
;; 以及只有商贩的对话菜单里才出现「看看货」这一条真实入口。
;; 全程不验证模型台词，也不跑推理。
;;
;; 无头运行：THEFORD_ACCEPTANCE=economy THEFORD_ACCEPTANCE_QUIT=1

(define (acceptance:steps)
  (list
    (list "note" "统一经济：铜钱、货摊买卖、熟人折扣与无套利校验；价格全在 Scheme，面板只画不存。" "3.6")
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "gm" "time 11:00")
    (list "clear-log")

    (list "note" "① 开局 12 文；只有四位商贩的菜单里多一条「看看货」，按钮只在这笔生意真的成立时可点。" "2.8")
    (list "assert-coins" "12")
    (list "assert-shop-topic" "innkeeper" "yes")
    (list "assert-shop-topic" "smith" "yes")
    (list "assert-shop-topic" "merchant" "yes")
    (list "assert-shop-topic" "axun" "no")
    ;; 只收不卖的货（gel）买价 0；只卖不收的货（meat / 铁剑）卖价 0。
    (list "assert-shop-price" "innkeeper" "item/food/meat" "12" "0" "yes" "no")
    (list "assert-shop-price" "innkeeper" "item/material/gel" "0" "1" "no" "no")
    (list "assert-shop-price" "merchant" "item/weapon/iron-sword" "54" "0" "no" "no")

    (list "note" "② 从真实对话入口点开货摊：面板画出的行数与 Scheme 的货单一致。" "3.0")
    (list "gm" "talk innkeeper")
    (list "assert-dialog" "open")
    (list "topic" "trade")
    (list "assert-shop" "innkeeper" "5")
    (list "click-panel-close" "shop")

    (list "note" "③ 把两块铁矿石卖给老王：3 文一块，扣货加钱走同一个 game:sell。" "2.8")
    (list "gm" "give ore 2")
    (list "shop" "smith")
    (list "shop-sell" "item/material/ore")
    (list "shop-sell" "item/material/ore")
    (list "assert-coins" "18")
    (list "assert-bag" "item/material/ore" "0")
    (list "assert-log" "卖出")

    (list "note" "④ 向货郎买一份干粮：12 文；再买一次钱不够，状态必须原样不动。" "3.0")
    (list "shop" "merchant")
    (list "shop-buy" "item/food/meat")
    (list "assert-coins" "6")
    (list "assert-bag" "item/food/meat" "1")
    (list "shop-buy" "item/food/meat")
    (list "assert-coins" "6")
    (list "assert-bag" "item/food/meat" "1")
    (list "assert-log" "铜钱不够")

    (list "note" "⑤ 不卖的货买不到：药摊不卖矿石，拒绝后钱袋仍不变。" "2.6")
    (list "shop" "apothecary")
    (list "shop-buy" "item/material/ore")
    (list "assert-coins" "6")
    (list "assert-log" "不卖")

    (list "note" "⑥ 亲近档买铁剑便宜十个百分点：54 → 49 文；交易本身不加熟识度。" "3.0")
    (list "relation" "merchant" "12")
    (list "assert-shop-price" "merchant" "item/weapon/iron-sword" "49" "0" "no" "no")
    (list "gm" "coin 100")
    (list "shop" "merchant")
    (list "assert-shop-status" "买货省 10%")
    (list "shop-buy" "item/weapon/iron-sword")
    (list "assert-coins" "51")
    (list "assert-bag" "item/weapon/iron-sword" "1")
    (list "assert-relation-count" "merchant" "12")

    (list "note" "⑦ 钱袋进存档：存 51 文 → 改成 0 → 读档回到 51，买到的东西也跟着回来。" "3.0")
    (list "gm" "save")
    (list "assert-save-text" "(economy 51)")
    (list "gm" "coin 0")
    (list "assert-coins" "0")
    (list "gm" "loadgame")
    (list "assert-coins" "51")
    (list "assert-bag" "item/weapon/iron-sword" "1")
    (list "assert-bag" "item/food/meat" "1")

    (list "note" "⑧ 热重载回到开局的钱包；三条配方逐条验算，买原料打造再卖必亏。" "2.8")
    (list "gm" "reload")
    (list "assert-coins" "12")
    (list "assert-economy-audit" "3")
    (list "note" "经济闭环完成：掉落与采集有了长期出口，今后加物品只需一行基准价。" "2.4")))
