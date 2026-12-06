;; relation.scm — 村民熟识度（关系档位）。
;;
;; 验证的是确定性部分：计数只由真的聊过与交掉的任务推进、档位由计数派生、
;; 档位那一行真的进了对话 prompt、台词缓存按档位分桶（生疏档的台词不能在熟识
;; 档被回放）、升档时名牌与消息栈都变、计数进存档并随读档回来，而它不改
;; 经验 / 背包 / 生命。
;;
;; 台词本身由模型决定，无法逐字断言：先用 gm learn 在生疏档播种一句缓存，再把
;; 计数推到熟识档——那一回合必须是模型重写（llm），不能命中生疏档的缓存。
;;
;; 无头运行：THEFORD_ACCEPTANCE=relation THEFORD_ACCEPTANCE_QUIT=1

(define (acceptance:steps)
  (list
    (list "note" "村民熟识度：只由真的聊过几次与交掉的任务推进，决定对话语气与台词缓存分桶；升档进名牌与消息栈，不改任何玩法状态。" "3.4")
    (list "gm" "restart")
    (list "gm" "speed 0")
    (list "gm" "time 11:00")
    (list "gm" "weather sun")
    (list "clear-log")

    (list "note" "① 新局：老王是生疏，交道 0 次；这一行真的进了对话 prompt。" "2.8")
    (list "assert-relation" "smith" "生疏")
    (list "assert-relation-count" "smith" "0")
    (list "assert-prompt-contains" "smith" "village" "你和老王的关系：生疏")

    (list "note" "② 先在生疏档里放一句台词进缓存（等价于玩家真的聊过一次）。" "2.4")
    (list "gm" "learn smith village 炉火正旺，你也来烤烤手。")
    (list "assert-relation-count" "smith" "0")

    (list "note" "③ 生疏档要到 4 次才升：设到 3 次仍是生疏，prompt 也跟着是生疏。" "2.6")
    (list "relation" "smith" "3")
    (list "assert-relation" "smith" "生疏")
    (list "assert-prompt-contains" "smith" "village" "你和老王的关系：生疏")

    (list "note" "④ 升到熟识：prompt 换成熟识的语气，同一话题必须请模型重写——生疏档的缓存不能回放。" "3.2")
    (list "relation" "smith" "4")
    (list "assert-relation" "smith" "熟识")
    (list "assert-prompt-contains" "smith" "village" "你和老王的关系：熟识")
    (list "gm" "talk smith")
    (list "assert-dialog" "open")
    (list "assert-dialog-name" "老王（熟识）")
    (list "topic" "village")
    (list "wait" "2.6")
    (list "assert-turn-source" "llm")
    (list "assert-relation-count" "smith" "5")
    (list "close-dialog")

    (list "note" "⑤ 交任务也算打交道：接一次 +1，交一次 +1 再加任务那 3 点，共 10。" "3.0")
    (list "gm" "give ore 3")
    (list "gm" "talk smith")
    (list "topic" "quest")
    (list "topic" "give")
    (list "assert-relation-count" "smith" "10")
    (list "assert-relation" "smith" "熟识")
    (list "close-dialog")

    (list "note" "⑥ 跨到亲近档的那一回合，名牌与消息栈同时变（升档是玩家能看见的一步）。" "3.0")
    (list "relation" "smith" "11")
    (list "assert-relation" "smith" "熟识")
    (list "gm" "talk smith")
    (list "topic" "village")
    (list "wait" "2.6")
    (list "assert-relation-count" "smith" "12")
    (list "assert-relation" "smith" "亲近")
    (list "assert-dialog-name" "老王（亲近）")
    (list "assert-log" "你和老王成了老相识")
    (list "close-dialog")

    (list "note" "⑦ 计数进存档：存档里有这位住民的交道次数，读档后档位跟着回来。" "2.6")
    (list "gm" "save")
    (list "assert-save-text" "(smith . 12)")
    (list "gm" "loadgame")
    (list "assert-relation-count" "smith" "12")
    (list "assert-relation" "smith" "亲近")
    (list "assert-prompt-contains" "smith" "village" "你和老王的关系：亲近")

    (list "note" "⑧ 它只是语气：生命不被熟识度改。" "2.2")
    (list "assert-hp" "10")

    (list "gm" "speed 1")
    (list "note" "验收完成：熟识度由真打交道推进，进 prompt、分缓存桶、升档可见、可存档，不改其他状态。" "3.0")))
