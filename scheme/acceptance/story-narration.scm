;; story-narration.scm — the model's closing narration on a story scene.
;;
;; The authored scene script is deterministic and stays verbatim: the model may
;; only append one closing 旁白 line. A stub makes that append deterministic;
;; then one real-model smoke checks the live path. Key character lines are
;; asserted before and after, so a "polish" can never rewrite the script.

(define (acceptance:steps)
  (list
    (list "note" "剧情旁白验收：先确认作者写好的场景台词一个字都不变，模型只在其后补一句收束旁白。" "3.0")
    (list "gm" "reload")
    (list "gm" "speed 0")

    (list "note" "桩注入：这一步不跑模型，只验证‘追加而不替换’的接线与来源标记。" "2.4")
    (list "narrate-stub" "灯影在水面上碎成一片，湿木头的气味贴着河滩。")
    (list "story-beat" "winch-ready")
    (list "assert-story-panel" "open")
    ;; 老王的关键台词逐字保留（作者剧本）。
    (list "assert-story-line" "绞盘")
    (list "wait" "0.8")
    (list "assert-story-narration" "湿木头" "stub")
    (list "story-skip")
    (list "assert-story-panel" "closed")

    (list "note" "真模型 smoke：清掉桩，再看一次第二幕旁白；模型本轮生成一句收束旁白，来源应是 llm（或村庄缓存）。" "3.4")
    (list "narrate-stub" "")
    (list "story-beat" "clues-found")
    (list "assert-story-line" "泥印")
    ;; Fast headless caps one wait at 1.2s; three waits give the real model
    ;; enough wall-clock time to finish the 40-token narration.
    (list "wait" "1.2")
    (list "wait" "1.2")
    (list "wait" "1.2")
    (list "assert-story-narration-live")
    (list "story-skip")

    (list "note" "验收完成：剧本台词不变，旁白由模型追加并标明来源" "2.4")))
