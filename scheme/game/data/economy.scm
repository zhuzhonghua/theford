;; economy.scm — 统一经济的价格与货单（纯数据）。
;;
;; 这是「每物有用」的落点：每种可交易物品只有一行基准价，买卖价由
;; economy.scm 按本文件的倍率推导——买入价 = 基准价 × buy-rate × 熟人折扣，
;; 卖出价 = 基准价 × sell-rate。所有商贩卖同一种货的价格只差在货单与熟识度，
;; 不存在 NPC 各写一张价目表的情况。
;;
;; 数据形状：
;;   *economy-prices*   物品类型 symbol → 基准价（整数「文」）
;;   *shops*            npc symbol → 一行货单
;;     title  面板标题
;;     sells  玩家能买的物品类型列表
;;     buys   玩家能卖的物品类型列表
;;   *shop-discount*    熟识度档位 → 买入折扣（百分数）
;;   *buy-rate* / *sell-rate*  买入 / 卖出的基准价倍率（百分数）
;;
;; 价格必须满足「买原料 → 打造 → 卖成品」不赚钱：audit 用最便宜的买入价
;; （最高档折扣）与最贵的卖出价逐条验算配方，见 economy.scm::game:economy-audit。
;; 改价或改配方后跑 `load economy` 即可看到断言结果。
;;
;; Pure data. 取值一律走 table-ref，缺字段有默认。

(require "game.util")

(define *economy-starting-coins* 12)

(define *buy-rate* 150)   ; 买入 = 基准价 × 150%
(define *sell-rate* 50)   ; 卖出 = 基准价 × 50%

(define *economy-prices*
  (table
    (item/material/ore = 6)
    (item/material/log = 4)
    (item/material/stone = 1)
    (item/material/gel = 3)
    (item/material/herb = 4)
    (item/food/meat = 8)
    (item/medicine/salve = 14)
    (item/tool/axe = 18)
    (item/tool/iron-axe = 40)
    (item/weapon/iron-sword = 36)))

;; 熟人折扣只作用于买入；卖出价对所有人一致，防止靠反复倒卖刷钱。
(define *shop-discount*
  (table
    (stranger = 0)
    (known = 5)
    (close = 10)))

;; 只有这四位住民开摊；其余住民的话题菜单保持原样。
(define *shops*
  (table
    (innkeeper
      (title = "旅店小铺")
      (sells = '(item/food/meat item/material/log item/material/herb))
      (buys = '(item/material/log item/material/gel item/material/stone)))
    (apothecary
      (title = "陈婆的药摊")
      (sells = '(item/medicine/salve item/material/herb))
      (buys = '(item/material/herb item/material/gel)))
    (smith
      (title = "老王的铁匠铺")
      (sells = '(item/tool/axe item/weapon/iron-sword))
      (buys = '(item/material/ore item/material/stone item/material/gel)))
    (merchant
      (title = "货郎的挑子")
      (sells = '(item/material/ore item/food/meat item/tool/axe
                 item/medicine/salve item/weapon/iron-sword))
      (buys = '(item/material/ore item/material/log item/material/gel
                item/material/herb)))))
