;; relations.scm — 村民熟识度：档位表、来源权重、prompt 行。
;;
;; 玩家和每位住民的关系由一个计数决定：打过多少次交道。计数只来自两件已经
;; 存在的事——真的聊过一次（一个 talk 回合）、交掉一条任务。档位只决定
;; **说话的语气**与**台词缓存的分桶**，不改任务、剧情事实、日程、背包或经验。
;;
;; 数据形状：*relation-tiers* 按档位 id 索引一行；*relation-tier-order* 给出
;; 由低到高的顺序（hash table 没有顺序，升档判定要按这个顺序扫）。
;;   min    达到该档需要的交道次数
;;   label  给玩家看的中文档位名（对话框名牌与状态面板用）
;;   hint   进对话 prompt 的分寸说明，决定模型怎么说话
;;   note   升到该档时消息栈里那一行；{who} 由 relation.scm 填成村民名字
;;
;; Pure data. 取值一律走 table-ref，缺字段有默认。

(require "game.util")

(define *relation-tiers*
  (table
    (stranger
      (min = 0)
      (label = "生疏")
      (hint = "你们还不算熟，说话客气些，别自来熟。")
      (note = ""))
    (known
      (min = 4)
      (label = "熟识")
      (hint = "你们已经打过几次交道，说话可以随意些，能顺口提一句从前的事。")
      (note = "你和{who}熟识了些。"))
    (close
      (min = 12)
      (label = "亲近")
      (hint = "你们是老相识了，语气亲近，可以开个玩笑，不用客套。")
      (note = "你和{who}成了老相识。"))))

;; 由低到高。判定档位时取「min 已经达到」的最后一档。
(define *relation-tier-order* '(stranger known close))

;; 一次交道值多少。聊一回合算一次；交掉一条任务是玩家能为村民做的最重的
;; 事，所以一次顶三次。
(define *relation-gain*
  (table
    (chat = 1)
    (quest = 3)))

;; 对话 prompt 里的一行，{who}/{tier}/{hint} 每回合填。
(define *relation-prompt-line* "你和{who}的关系：{tier}（{hint}）")
