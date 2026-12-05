;; react.scm — NPC 自发评论（TODO 10.9）。
;;
;; 验证的是确定性部分：事件 → 附近村民 → 气泡的接线、来源标记、prompt 里
;; 真的有事件/人设/情境，以及反应只产出文本、不改变玩法状态。台词本身由
;; 模型决定，无法逐字断言：先用桩固定，再让真模型生成一次，同一情境第二次
;; 应命中 learned 缓存。
;;
;; 无头运行：THEFORD_ACCEPTANCE=react THEFORD_ACCEPTANCE_QUIT=1

(define (acceptance:steps)
  (list
    (list "note" "NPC 自发评论：身边发生事件后，附近村民冒一句短气泡；台词走 LLM/缓存，不改变玩法状态。" "3.0")
    ;; A replay must start from a known state: the learned cache, xp, bag and
    ;; entities from an earlier session would otherwise leak into assertions.
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "gm" "time" "11:00")
    (list "gm" "weather" "sun")
    ;; 像玩家一样走到要冒泡的村民旁边，而不是瞬移；这样回放里能真的看到气泡。
    (list "walk-to-npc" "innkeeper")
    (list "assert-near-entity" "npc:innkeeper" "56")
    (list "wait" "0.6")

    (list "note" "① 桩注入：不跑模型，只验证事件→村民→气泡的接线与来源标记。" "2.6")
    (list "react-stub" "这棵树倒得干脆，木料够打一副好犁。")
    (list "react" "tree-felled" "innkeeper" "")
    (list "assert-react" "木料" "stub" "tree-felled" "innkeeper" "fit")
    ;; The one-word GM entry goes through the same request/bubble path.
    (list "gm" "bubble innkeeper")
    (list "assert-react" "木料" "stub" "notice" "innkeeper")

    (list "note" "② 事件真的进了 prompt：事件描述、NPC 人设与当前情境都在同一段文字里。" "2.6")
    (list "assert-react-prompt" "tree-felled" "innkeeper" "" "旁边的一棵树刚被砍倒")
    (list "assert-react-prompt" "tree-felled" "innkeeper" "" "张掌柜")
    (list "assert-react-prompt" "weather" "innkeeper" "rain" "天气转成了下雨")

    (list "note" "③ 清掉桩：真模型生成一次天气反应；同一情境再触发一次应命中村庄缓存。" "3.4")
    (list "react-stub" "")
    (list "react" "weather" "innkeeper" "rain")
    (list "assert-react" "" "llm" "weather" "innkeeper")
    (list "react" "weather" "innkeeper" "rain")
    (list "assert-react" "" "cache" "weather" "innkeeper")

    (list "note" "④ 反应只是叙述：经验、背包、生命一个都没变。" "2.2")
    (list "assert-xp" "0")
    (list "assert-bag-slots" "0")
    (list "assert-hp" "10")

    (list "gm" "speed 1")
    (list "note" "验收完成：NPC 会就身边的事件开口，台词来自 LLM/缓存，玩法状态不变。" "2.6")))
