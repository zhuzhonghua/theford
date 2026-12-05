;;; 支线池 · 阿笋：剧情前置 + 两条村口支线，全玩家操作。
;;; GM 中输入：load quest-pool-axun

(require "acceptance.quest-pool-play")

(define (qpp-axun:steps)
  (append
    (qpp:begin "阿笋")
    (qpp:story-nails)

    (list (list "note" "支线 1/2「那一截断口」：走到河滩再看一次断缆，回来当面说" "2.6"))
    (qpp:accept "axun" "axun-cut-end")
    (qpp:inspect "rope-end")
    (qpp:report "axun" "axun-cut-end")

    (list (list "note" "支线 2/2「口袋里的石子」：石头没有自然产出点，GM 只补背包，交差走话题" "2.6"))
    (qpp:accept "axun" "axun-pebbles")
    (qpp:stock "stone" 3)
    (qpp:give "axun" "axun-pebbles")

    (qpp:side-summary '("axun-cut-end" "axun-pebbles"))
    (qpp:done "阿笋" 2)))

(define (acceptance:steps) (qpp-axun:steps))
