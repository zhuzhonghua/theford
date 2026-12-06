;; life.scm — 今日村中事（每日村庄小事）。
;;
;; 验证的是确定性部分：白名单选角、一天只有一件、那一句真的进了对话 prompt、
;; 跨天重新抽、消息栈只多一条、不改任何玩法状态、结果进存档并随读档回来。
;; 台词本身由模型决定，无法逐字断言：先用桩固定，再让真模型写一次；
;; 最后一段是玩家视角的那条路——真的打开对话、选「聊聊村子」、让模型写一句。
;;
;; 无头运行：THEFORD_ACCEPTANCE=life THEFORD_ACCEPTANCE_QUIT=1

(define (acceptance:steps)
  (list
    (list "note" "今日村中事：每天一件小事。人物与地点由 Scheme 按天从白名单挑，模型只写一句；只进对话情境与消息栈，不改玩法状态。" "3.2")
    ;; A replay must start from a known state: the clock, the weather and the
    ;; message stack from an earlier script would otherwise leak into asserts.
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "gm" "time 11:00")
    (list "gm" "weather sun")
    (list "clear-log")

    (list "note" "① 桩注入：不跑模型，验证当天那一句真的进了对话 prompt 的「村里今天」行。" "2.8")
    (list "life-stub" "水渠边的木闸卡住了，石磨伯自己拿撬棍顶开的。")
    (list "assert-prompt-contains" "innkeeper" "village" "村里今天：水渠边的木闸卡住了")

    (list "note" "② 它只是叙述：经验、背包、生命一个都没变。" "2.2")
    (list "assert-xp" "0")
    (list "assert-bag-slots" "0")
    (list "assert-hp" "10")

    (list "note" "③ 结果进存档：当天这件小事随存档落盘。" "2.2")
    (list "gm" "save")
    (list "assert-save-text" "水渠边的木闸卡住了")

    (list "note" "④ 清桩后跨天：真的请模型写一件新事，消息栈只多一条。" "3.4")
    (list "life-stub" "")
    ;; 11:00 已经是 11:00，同点跳时间等于「跳到明天 11:00」。
    (list "gm" "time 11:00")
    (list "life")
    (list "assert-log" "今日村中事")
    ;; A second ask on the same day replays the cache and must not announce
    ;; again: one game day is one piece of village news.
    (list "life")
    (list "assert-log-count" "今日村中事" "1")
    ;; The day is part of the cache key, so yesterday's stub cannot leak into
    ;; today's prompt.
    (list "assert-prompt-not-contains" "innkeeper" "village" "木闸")

    (list "note" "⑤ 读档回到第一天：缓存的那一句跟着回来。" "2.6")
    (list "gm" "loadgame")
    (list "assert-prompt-contains" "innkeeper" "village" "水渠边的木闸卡住了")

    ;; 玩家的那条路：真的打开对话、选「聊聊村子」，让模型拿今天这件小事写一句。
    ;; 必须放在所有 assert-prompt-not-contains 之后——这一回合的台词会进
    ;; {history}，此后每个 prompt 都带着它，前一天那条桩就再也断言不出去了。
    (list "note" "⑥ 玩家真的去聊一次：面板打开、选「聊聊村子」、模型这一回合自己写一句。断的是「这一回合确实请了模型」，不是文案内容。" "3.2")
    (list "gm" "talk innkeeper")
    (list "assert-dialog" "open")
    (list "topic" "village")
    (list "wait" "2.6")
    (list "assert-turn-source" "llm")
    (list "close-dialog")

    (list "gm" "speed 1")
    (list "note" "验收完成：村里每天有一件自己的小事，它进对话情境、进消息栈、进存档，但不改任何玩法状态。" "2.8")))
