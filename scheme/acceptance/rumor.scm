;;; 10.8 验收：村庄传闻（一个 NPC 学到的台词能被另一个 NPC 引用）。
;;; GM 中输入：load rumor
;;;
;;; 台词本身由模型决定，无法逐字断言；这里断言的是确定性部分：
;;;   1. 传播白名单（data/rumor.scm）只让指定 NPC 听到指定话题；
;;;   2. 引用的是源 NPC 在**同一情境桶**（任务状态 + 时段 + 天气）里的 learned 台词；
;;;   3. 该台词真的进入听众这一回合的 prompt（与真实回合同一个 build-prompt）。
;;; 源台词用 GM learn 写进 learned 缓存（与真实生成走同一个 learn-put!），
;;; 换天气 / 换时段后必须不再传播，换回来又恢复。
;;; 无头运行：THEFORD_ACCEPTANCE=rumor THEFORD_ACCEPTANCE_QUIT=1

(define (acceptance:steps)
  (list
    (list "note" "传闻验收：老王对玩家说过的话，张掌柜在同样情境下能接着传" "2.8")
    (list "gm" "speed 0")
    (list "gm" "weather sun")
    (list "gm" "time 11:00")

    (list "note" "还没有人说过什么：张掌柜这里没有传闻" "2.2")
    (list "assert-no-rumor" "innkeeper" "village")
    (list "assert-prompt-not-contains" "innkeeper" "village" "炉火今天烧得正旺")

    (list "note" "老王先说了这句话，随后张掌柜再聊村子：传闻进入他的 prompt" "3.0")
    (list "gm" "learn smith village 炉火今天烧得正旺")
    (list "assert-rumor" "innkeeper" "village" "smith" "炉火今天烧得正旺")
    (list "assert-prompt-contains" "innkeeper" "village" "村里最近的传闻")
    (list "assert-prompt-contains" "innkeeper" "village" "老王")
    (list "assert-prompt-contains" "innkeeper" "village" "炉火今天烧得正旺")

    (list "note" "真实对话也走同一条路径：问张掌柜村子，模型拿到传闻行后自己组织台词" "3.0")
    (list "gm" "talk innkeeper")
    (list "assert-dialog" "open")
    (list "topic" "village")
    (list "wait" "2.6")
    (list "assert-turn-source" "llm")
    (list "close-dialog")

    (list "note" "白名单外的村民听不到：陈婆与老王之间没有这条传播边" "2.4")
    (list "assert-no-rumor" "apothecary" "village")
    (list "assert-prompt-not-contains" "apothecary" "village" "炉火今天烧得正旺")

    (list "note" "话题也要对上：张掌柜问活计时不会引用老王聊村子的那句" "2.2")
    (list "assert-no-rumor" "innkeeper" "work")

    (list "note" "换天气就不传：learned 按天气分桶，晴天的话不会在雨天冒出来" "2.8")
    (list "gm" "weather rain")
    (list "assert-no-rumor" "innkeeper" "village")
    (list "assert-prompt-not-contains" "innkeeper" "village" "炉火今天烧得正旺")

    (list "note" "换回晴天同一时刻，传闻重新可用（证明只是情境桶不同，不是丢了）" "2.4")
    (list "gm" "weather sun")
    (list "assert-rumor" "innkeeper" "village" "smith" "炉火今天烧得正旺")

    (list "note" "换时段也不传：晚上八点属于另一个情境桶" "2.4")
    (list "gm" "time 20:00")
    (list "assert-no-rumor" "innkeeper" "village")
    (list "assert-prompt-not-contains" "innkeeper" "village" "炉火今天烧得正旺")
    (list "gm" "time 11:00")
    (list "assert-rumor" "innkeeper" "village" "smith" "炉火今天烧得正旺")

    (list "note" "另一条传播边：陈婆聊活计的话，张掌柜问活计时能听到" "2.4")
    (list "gm" "learn apothecary work 药圃里的薄荷长得正好")
    (list "assert-rumor" "innkeeper" "work" "apothecary" "药圃里的薄荷长得正好")
    (list "assert-prompt-contains" "innkeeper" "work" "药圃里的薄荷长得正好")

    (list "note" "跨图也有传闻边：旧渡口的老渡工说过的话，守林人在林子里会提起" "2.4")
    (list "gm" "learn ferryman village 旧渡口的缆绳该换了")
    (list "assert-rumor" "forester" "village" "ferryman" "旧渡口的缆绳该换了")
    (list "assert-prompt-contains" "forester" "village" "旧渡口的缆绳该换了")

    (list "gm" "weather auto")
    (list "gm" "speed 1")
    (list "note" "验收完成：传闻按白名单与情境桶传播，并且真的进入了听众的 prompt" "2.4")))
