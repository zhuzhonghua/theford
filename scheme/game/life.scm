;; life.scm — 今日村中事（daily village event）。
;;
;; 每天一件小事：人物与地点由这里按「游戏日 + 世界种子」从白名单里挑，模型只
;; 把这件事写成一句中文。产出是**叙述**，不是状态——不写任务、剧情事实、NPC
;; 日程、背包或经验，也不参与任何判定（与 talk.scm 的 react / narrate 同类）。
;;
;; 两条读取路径，刻意分开：
;;   game:life         当天的那一句（没有就生成一次）。Godot 在跨天时调一次。
;;   life-prompt-line  只读当天已有（或兜底）的那一句，供对话 prompt 的 {life}。
;; 生成只发生在 game:life 里，所以**对话回合永远不会为它多等一次推理**——
;; 这是 map-text 首版把按 E 阅读拖慢 0.7s 后定下的规矩。
;;
;; 缓存 key 就是游戏日：一天只有一件，不按情境桶重抽（learned 缓存带时辰/天气
;; 桶，用在这里会一天之内换出好几件事）。结果进存档槽 'life，热重载清空。

(require "game.util")
(require "game.data.life-events")
(require "game.data.people")
(require "game.data.dialogue")
(require "game.time")
(require "game.llm")
(require "game.npcs")
(require "game.story")

;; (day line tier) — the event of that game day, or '() when nothing yet.
(define *life* '())

;; Acceptance stub: when set, game:life returns it verbatim and no model runs.
(define *life-line-hook* #f)

(define (life-day)
  (car (clock-at *tick*)))

;; Deterministic pick from a whitelist: the same day and world seed always
;; choose the same villager and the same place, so a reload cannot reshuffle
;; today's event and no extra state has to be saved to remember the choice.
;; Integer modulo only — no floats, and the index can never exceed the list.
(define (life-pick lst salt)
  (if (null? lst)
      #f
      (list-ref lst
                (modulo (+ (* (life-day) 7919)
                           (* (world-seed) 104729)
                           salt)
                        (length lst)))))

;; (who . place) — a symbol from data/people.scm and a name from
;; data/life-events.scm. Both are already the Chinese the player sees.
(define (life-cast)
  (cons (life-pick *npcs* 11) (life-pick *life-places* 29)))

;; "老王@村口的井台" — the cast as one string, for the mechanism HUD and for
;; acceptance (it asserts the same names reach the prompt).
(define (life-cast-text cast)
  (string-append (npc-display (car cast)) "@" (cdr cast)))

(define (life-weather-label)
  (let* ((w (current-weather))
         (label (table-ref *weather-labels* w #f)))
    (if (string? label) label (symbol->string w))))

(define (build-life-prompt day who place)
  (string-fill *life-prompt-template*
    (list (cons "{lifesys}" *life-sys*)
          (cons "{day}" (number->string day))
          (cons "{weather}" (life-weather-label))
          (cons "{who}" (npc-display who))
          (cons "{place}" place)
          (cons "{story}" (story:prompt-line)))))

(define (life-canned-line who place)
  (string-fill (life-pick *life-canned* 7)
    (list (cons "{who}" (npc-display who))
          (cons "{place}" place))))

;; The cached line for `day`, or #f. A tier that does not serve the current
;; setting counts as a miss, so raising the quality may ask the model again.
(define (life-cached day)
  (if (and (pair? *life*) (= (car *life*) day))
      (let ((line (cadr *life*))
            (tier (caddr *life*)))
        (if (and (string? line) (not (string=? line "")) (tier-serves? tier))
            line
            #f))
      #f))

(define (life-tokens)
  (cond ((eq? *ai-quality* 'low) 32)
        ((eq? *ai-quality* 'high) 56)
        (else 40)))

;; (line source cast) — source = llm | cache | stub | canned | fallback.
;; Godot calls this once per game day, from the frame poll that already watches
;; the clock. Never from a dialogue turn or a tick hook: one inference per day is
;; affordable, one inference inside the tick loop is not.
(define (game:life)
  (let* ((day (life-day))
         (cast (life-cast))
         (who (car cast))
         (place (cdr cast))
         (cast-text (life-cast-text cast))
         (hit (life-cached day)))
    (cond
      (*life-line-hook* (list *life-line-hook* "stub" cast-text))
      (hit (list hit "cache" cast-text))
      ((not (ai-asks?))
       (list (life-canned-line who place) "canned" cast-text))
      (else
       (let ((line (generate-line (build-life-prompt day who place) (life-tokens))))
         (cond ((string=? line "")
                (list (life-canned-line who place) "fallback" cast-text))
               (else
                (set! *life* (list day line *ai-quality*))
                (list line "llm" cast-text))))))))

;; Read-only view for the chat prompt: today's line if the model already wrote
;; one, otherwise the canned sentence for the same cast. Never generates — the
;; line is empty only when the data has no places at all.
(define (life-prompt-line)
  (let* ((day (life-day))
         (hit (life-cached day)))
    (cond (*life-line-hook* (string-append "村里今天：" *life-line-hook*))
          (hit (string-append "村里今天：" hit))
          (else
           (let ((cast (life-cast)))
             (if (car cast)
                 (string-append "村里今天："
                                (life-canned-line (car cast) (cdr cast)))
                 ""))))))

;; ---- debug / acceptance ------------------------------------------------------
;; "" clears the stub and today's cache, so the model speaks again. A non-empty
;; line also seeds today's cache: the chat prompt reads the cache, and a stub has
;; to be visible there without running the model.
(define (game:debug-set-life-line line)
  (let ((text (if (string? line) line "")))
    (if (string=? text "")
        (begin (set! *life-line-hook* #f)
               (set! *life* '()))
        (begin (set! *life-line-hook* text)
               (set! *life* (list (life-day) text 'high))))
    text))

;; The exact prompt today's event would use, without running the model.
(define (game:debug-life-prompt)
  (let* ((cast (life-cast)))
    (build-life-prompt (life-day) (car cast) (cdr cast))))

(define (reset-life!)
  (set! *life* '())
  (set! *life-line-hook* #f))

;; ---- save slot ---------------------------------------------------------------
(register-save-slot! 'life (lambda () *life*) (lambda (v) (set! *life* v)) '())
