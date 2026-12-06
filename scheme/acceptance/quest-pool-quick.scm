;;; 支线池「快速全量」验收。GM 中输入：load quest-pool-quick
;;;
;;; 目的：改完支线数据后，用几十步把 32 条支线全部过一遍，确认每条都能
;;; 接、能推进目标、能交差拿奖励。不依赖走位 / NPC 寻路 / 世界状态，所以
;;; 不会因为「走不到 NPC 旁」这类偶发问题中断，几秒就能跑完。
;;;
;;; 分工：
;;;   quest-pool-quick  —— 快速全量覆盖（本脚本，日常回归用）
;;;   quest-pool        —— 代表性支线的真实走位、可接标记、HUD、存档
;;;   quest-pool-all    —— 七份玩家操作子脚本串接，完整走位演示（1095 步）
;;; 三者覆盖同一批 32 条支线，前者快而稳，后两者证明玩家真的能玩到。
;;;
;;; 驱动走 quest.scm 唯一的状态入口 apply-intent-for，物品用 GM 同源的
;;; game:debug-give 注入；不是伪造 stage，所以进度/奖励都按真实路径更新。
;;; 剧情任务先 qset-stage! 标完成——它们已有 story-chain / quests 验收覆盖，
;;; 这里只需要队列腾空，让支线能被逐条派发。

(require "game.quest")

(define qf:story-ids
  '(smith-ore apothecary-herbs clues ferry forester-traces axun-nails market-supply))

;; 32 条支线，与 data/quest-templates.scm 的 *side-quest-ids* 一致。
;; 顺序按发布者分组，方便日志里一眼看出哪个 NPC 的哪几条出了问题。
(define qf:side-ids
  '(smith-firewood smith-quench smith-stele
    apothecary-rainherb apothecary-bowl apothecary-gel
    innkeeper-ledger innkeeper-stove innkeeper-tea
    axun-cut-end axun-pebbles
    forester-board forester-boughs forester-old-tree
    ferryman-firewood ferryman-tide ferryman-lantern ferryman-driftwood
    merchant-tea-herb merchant-wax merchant-crate merchant-market-sign merchant-weight
    miller-sacks miller-old-tree miller-lamp
    potter-firewood potter-stones potter-kiln-sign
    gardener-props gardener-herbs gardener-old-tree))

(define qf:trace "")

;; advance-to! 完成时所返回的 status 是 'accepted（「这个动作被接受了」），
;; 不是最终状态，所以轨迹里只画「状态 → 动作」，结尾另外拼上 qstate-sym。
(define (qf:trace-put state intent)
  (set! qf:trace
        (string-append qf:trace
                       (if (string=? qf:trace "") "" " → ")
                       (symbol->string state) "→" (symbol->string intent))))

(define (qf:reset!)
  (for-each (lambda (id) (qset-stage! id 100)) qf:story-ids)
  (for-each (lambda (id) (qset-stage! id 10)) qf:side-ids))

;; Drive one quest to completion through the real intent state machine.
;; fetch:       accept → give
;; ask-fetch:   accept → talk → give
;; site-fetch:  accept → target → give
;; errand:      accept → target → talk
;; 返回推进步数；状态轨迹写进 qf:trace，失败时 note 会指出停在哪一步。
(define (qf:drive id)
  (set! qf:trace "")
  (let loop ((n 0))
    (if (>= n 10)
        (begin (set! qf:trace (string-append qf:trace " → 状态推进超时")) -1)
        (let ((state (qstate-sym id)))
          (if (eq? state 'completed)
              n
              (let* ((stage (qcur id))
                     (obj (table-ref stage 'objective #f))
                     (kind (if obj (obj-kind id obj) 'none))
                     (intent (cond ((eq? state 'not-offered) 'accept)
                                   ((eq? kind 'talk) 'talk)
                                   ((eq? kind 'target) 'target)
                                   ((eq? kind 'count) 'give)
                                   (else 'idle)))
                     (verdict
                       (if (eq? intent 'give)
                           (let ((type (obj-type id obj))
                                 (need (obj-need id obj)))
                             (if type (game:debug-give type need))
                             (apply-intent-for id 'give))
                           (apply-intent-for id intent)))
                     (status (car verdict)))
                (qf:trace-put state intent)
                (if (eq? status 'rejected)
                    (begin (set! qf:trace (string-append qf:trace " → 拒绝"))
                           -1)
                    (loop (+ n 1)))))))))

;; 每驱动一条立刻生成 note + 断言，note 显示的就是这条自己的状态轨迹。
(define (qf:step id)
  (let ((n (qf:drive id)))
    (list
      (list "note"
            (string-append (symbol->string id) "：" qf:trace
                           " ⇒ " (symbol->string (qstate-sym id))
                           "（推进 " (number->string n) " 步）") "1.0")
      (list "assert-quest" (symbol->string id) "completed")
      (list "assert-quest-available" (symbol->string id) "0"))))

(define (acceptance:steps)
  (qf:reset!)
  (append
    (list
      (list "note" "支线池快速全量：32 条支线逐条接、做、交（走真实状态机，不靠走位）" "2.8")
      (list "gm" "speed 0")
      (list "gm" "time 09:00")
      (list "assert-quest-count" "39"))
    (apply append (map qf:step qf:side-ids))
    (list
      (list "assert-quest-count" "39")
      (list "note" "验收完成：32 条支线都能走完整生命周期" "2.8"))))
