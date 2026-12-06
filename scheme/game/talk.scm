;; talk.scm — conversation flow: topic menu, greetings, prompts, learned lines.
;;
;; Order matters: Scheme judges the intent FIRST (quest.scm changes state),
;; then the LLM narrates — it may never see a state it did not produce.
;;
;; Each NPC may be the giver of one quest. Dialogue that belongs to that quest
;; (menu, greeting, prompt, canned milestone) is read from the quest's data and
;; state; villagers without a quest keep the shared village menu and pure LLM
;; chat. Several quests can be active at once because all state is keyed by
;; quest id, not by a single global stage.

(require "game.util")
(require "game.data.dialogue")
(require "game.data.reactions")
(require "game.data.rumor")
(require "game.time")
(require "game.llm")
(require "game.data.types")
(require "game.npcs")
(require "game.quest")
(require "game.story")
(require "game.entities")
(require "game.map-text")
(require "game.life")
(require "game.relation")
(require "game.economy")
(require "game.gift")

;; ---- topic menu per NPC, depending on its quest's state ---------------------
;; The quest giver's menu comes from the current stage's data (the accepted
;; stage has distinct carry/empty menus); everyone else uses the shared menu.
;; The {carried} placeholder in the give label is interpolated here.

;; GDScript passes npc ids as strings; convert once here, symbols inside.
(define (game:topics npc)
  (topics-for (string->symbol npc)))

(define (topics-for npc)
  (let* ((qid (quest-for-npc npc))
         (menu (or (and qid (qtopics qid)) *default-topics*))
         (carried (number->string
                    (if qid (qobjective-carried qid) (ore-carried))))
         (base (map (lambda (p)
                      (cons (car p)
                            (string-replace-all (cdr p) "{carried}" carried)))
                    menu)))
    ;; Shopkeepers keep their quest menu intact; trading is one extra choice
    ;; at the end, so a villager with a story chain still leads with the plot.
    ;; Gifting is offered by everyone — it is a UI action like trading, not a
    ;; conversation turn, and neither the model nor the quest engine judges it.
    (let* ((with-shop (if (shopkeeper? npc)
                          (append base (list (cons 'trade "看看货 / 做点生意")))
                          base)))
      (append with-shop (list (cons 'gift "送点东西"))))))

;; The bridge passes topics back as symbols; strings also tolerated.
(define (topic-key t)
  (cond ((symbol? t) t)
        ((string? t) (string->symbol t))
        (else 'greet)))

;; ---- greetings --------------------------------------------------------------
;; Quest givers keep their stage's scripted greeting (deterministic rule output,
;; not chatter). Everyone else greets through the same LLM path as any topic —
;; no canned roster lines exist any more.

(define (game:greet npc)
  (greeting-for (string->symbol npc)))

(define (greeting-for npc)
  (let* ((qid (quest-for-npc npc))
         (scripted (and qid (qcur-field qid 'greet #f))))
    (if scripted
        (list scripted (qtext qid) (ore-carried) (relation-label npc))
        (let* ((player-text (or (table-ref *topic-utterances* 'greet) "……"))
               (prompt (build-prompt npc 'greet player-text (cons 'ignored "") qid))
               (generated (llm-line npc 'greet qid prompt)))
          (list (car generated) (if qid (qtext qid) "") (ore-carried)
                (relation-label npc))))))

;; ---- prompt / fallback ------------------------------------------------------

;; Situation comes from the same sources the presentation layer reads: the
;; clock/weather from time.scm and the NPC's current schedule step from
;; npcs.scm. Scheme already decides all three, so no world query is needed.
;; Labels live in data/dialogue.scm; an unknown symbol falls back to its name.
(define (situation-label tbl sym)
  (let ((v (table-ref tbl sym #f)))
    (if (string? v) v (symbol->string sym))))

(define (two-digit n)
  (let ((s (number->string n)))
    (if (< (string-length s) 2) (string-append "0" s) s)))

;; The template itself (and every literal in it) lives in data/dialogue.scm;
;; this function only supplies the per-turn values.
(define (build-prompt npc topic player-text status qid)
  (let* ((now (clock-at *tick*))
         (hour (cadr now))
         (activity (cadr (npc-plan npc hour)))
         (rum (rumor-prompt npc topic))
         (life (life-prompt-line)))
    (string-fill *prompt-template*
      (list (cons "{persona}" (npc-persona npc))
            (cons "{sys}" (string-append *sys-instruction*
                                          (if (string=? rum "") "" *rumor-sys*)
                                          (if (string=? life "") "" *life-sys*)))
            (cons "{quest}" (if qid (qtext qid) "在村里随便走走"))
            (cons "{item}" (if qid (qfield qid 'pack-item "") ""))
            (cons "{carried}" (number->string
                                (if qid (qobjective-carried qid) (ore-carried))))
            (cons "{status}" (symbol->string (car status)))
            (cons "{reason}" (cdr status))
            (cons "{hint}" (if qid (qhint qid (car status)) ""))
            (cons "{day}" (number->string (car now)))
            (cons "{hour}" (two-digit hour))
            (cons "{minute}" (two-digit (caddr now)))
            (cons "{weather}" (situation-label *weather-labels* (current-weather)))
            (cons "{who}" (npc-display npc))
            (cons "{activity}" (situation-label *activity-labels* activity))
            ;; How well the player knows this villager. The same tier is a
            ;; dimension of the learned-line cache key below, so a 生疏 line is
            ;; never replayed once the player has become 熟识.
            (cons "{relation}" (relation-prompt-line npc))
            (cons "{story}" (story:prompt-line))
            ;; Today's village news is read from the day's cache only; the
            ;; generation happens in game:life (Godot asks once per day), so a
            ;; dialogue turn never waits for a second inference.
            (cons "{life}" life)
            (cons "{rumor}" rum)
            (cons "{history}" (hist-recent (or qid 'chat) npc 6))
            (cons "{player}" player-text)))))

;; Debug: the exact prompt a turn would build, without running the model or
;; changing any state. Acceptance uses it to verify that time/weather/schedule
;; reach the LLM input, which is otherwise only observable by reading a reply.
(define (game:debug-talk-prompt npc topic)
  (let* ((n (string->symbol npc))
         (t (topic-key topic))
         (qid (quest-for-npc n))
         (text (or (table-ref *topic-utterances* t) "")))
    (build-prompt n t text (cons 'ignored "") qid)))

;; Debug: what would the target hear from the rumor channel right now, as
;; (source-id line) — or () when no edge or no matching learned line. Runs no
;; model and changes no state, so acceptance can assert propagation rules.
;; ---- readable fixtures: narrator, not rule author ---------------------------
;; A stele/sign/old tree has authored prose. E reads it. When the local model is
;; available we append one streamed detail, using the same generation, streaming
;; and situation cache as NPC chat. There is no grammar, parser, validator or
;; sandbox because prose changes no world state.

(define *read-line-hook* #f)

(define (game:debug-set-read-line line)
  (set! *read-line-hook* line)
  line)

(define (read-key host)
  (learn-key (string->symbol host) 'read #f))

(define (read-tokens)
  (cond ((eq? *ai-quality* 'low) 32)
        ((eq? *ai-quality* 'high) 48)
        (else 40)))

(define (build-read-prompt name text)
  (let* ((now (clock-at *tick*))
         (hour (cadr now)))
    (string-fill *read-prompt-template*
      (list (cons "{readsys}" *read-sys*)
            (cons "{name}" name)
            (cons "{text}" text)
            (cons "{day}" (number->string (car now)))
            (cons "{hour}" (two-digit hour))
            (cons "{minute}" (two-digit (caddr now)))
            (cons "{weather}" (situation-label *weather-labels* (current-weather)))
            (cons "{story}" (story:prompt-line))))))

;; (base flavor source) — source = llm|cache|canned|stub|fallback.
;; The authored line is always first; the model may only add one detail.
(define (game:read host)
  (let* ((id (if (symbol? host) host (string->symbol host)))
         (ty (entity-type id))
         (name (map-text:host-title id (type-name ty)))
         (base (entity-read-text id))
         (key (read-key host)))
    (cond (*read-line-hook* (list base *read-line-hook* "stub"))
          ((learn-get key) (list base (learn-get key) "cache"))
          ((not (ai-asks?)) (list base "" "canned"))
          (else
           (let ((line (generate-line (build-read-prompt name base) (read-tokens))))
             (cond ((string=? line "")
                    (list base "" "fallback"))
                   (else
                    (learn-put! key line)
                    (list base line "llm"))))))))

;; ---- story scene narration ---------------------------------------------------
;; A story scene's authored lines are the deterministic script: Scheme already
;; decided what happened, and key lines stay verbatim. The model may only add
;; one closing narration line, cached per (beat, daypart, weather) with the same
;; tier rules as chat. A failure (empty line) leaves the scene exactly as written.

(define *narrate-line-hook* #f)

(define (game:debug-set-narrate-line line)
  (set! *narrate-line-hook* (if (string=? line "") #f line))
  line)

(define (narrate-key beat)
  (learn-key 'narrator (string->symbol beat) #f))

(define (narrate-tokens)
  (cond ((eq? *ai-quality* 'low) 32)
        ((eq? *ai-quality* 'high) 48)
        (else 40)))

(define (build-narrate-prompt title lines)
  (let* ((now (clock-at *tick*))
         (hour (cadr now)))
    (string-fill *narrate-prompt-template*
      (list (cons "{narratesys}" *narrate-sys*)
            (cons "{title}" title)
            (cons "{lines}" (string-join lines "\n"))
            (cons "{day}" (number->string (car now)))
            (cons "{hour}" (two-digit hour))
            (cons "{minute}" (two-digit (caddr now)))
            (cons "{weather}" (situation-label *weather-labels* (current-weather)))
            (cons "{story}" (story:prompt-line))))))

;; (line source) — source = llm|cache|canned|stub|fallback. The caller appends
;; the line after the authored script; an empty line means "nothing to add".
(define (game:narrate beat title lines)
  (let ((key (narrate-key beat)))
    (cond (*narrate-line-hook* (list *narrate-line-hook* "stub"))
          ((learn-get key) (list (learn-get key) "cache"))
          ((not (ai-asks?)) (list "" "canned"))
          (else
           (let ((line (generate-line (build-narrate-prompt title lines)
                                      (narrate-tokens))))
             (cond ((string=? line "") (list "" "fallback"))
                   (else (learn-put! key line) (list line "llm"))))))))

;; ---- spontaneous reactions ---------------------------------------------------
;; A notable event near a villager earns one short comment. Godot owns who is
;; near and what happened (it has the positions and the scene), Scheme owns the
;; wording: same generation, streaming and situation cache as chat. A reaction
;; is pure narration — nothing here touches quests, facts, schedules or items.

(define *react-line-hook* #f)

(define (game:debug-set-react-line line)
  (set! *react-line-hook* (if (string=? line "") #f line))
  line)

(define (react-tokens)
  (cond ((eq? *ai-quality* 'low) 24)
        ((eq? *ai-quality* 'high) 40)
        (else 32)))

;; The detail token stays raw across the bridge (a weather symbol, a map id, a
;; quest id); the player-facing wording comes from the data that already owns
;; it, so the shell never hardcodes Chinese display names.
(define (react-detail event detail)
  (cond ((string=? detail "") "")
        ((eq? event 'weather)
         (situation-label *weather-labels* (string->symbol detail)))
        ((eq? event 'map-enter)
         (let ((m (map-get (string->symbol detail))))
           (if m (table-ref m 'name detail) detail)))
        ((eq? event 'quest)
         (let ((def (quest-def (string->symbol detail))))
           (if def (table-ref def 'title detail) detail)))
        (else detail)))

(define (react-event-text event detail)
  (string-fill (table-ref *react-events* event "身边刚刚发生了点事。")
               (list (cons "{detail}" (react-detail event detail)))))

(define (build-react-prompt npc event detail)
  (let* ((now (clock-at *tick*))
         (hour (cadr now))
         (activity (cadr (npc-plan npc hour))))
    (string-fill *react-prompt-template*
      (list (cons "{persona}" (npc-persona npc))
            (cons "{reactsys}" *react-sys*)
            (cons "{event}" (react-event-text event detail))
            (cons "{day}" (number->string (car now)))
            (cons "{hour}" (two-digit hour))
            (cons "{minute}" (two-digit (caddr now)))
            (cons "{weather}" (situation-label *weather-labels* (current-weather)))
            (cons "{who}" (npc-display npc))
            (cons "{activity}" (situation-label *activity-labels* activity))
            (cons "{story}" (story:prompt-line))))))

;; Event type is part of the key, so "the tree fell" and "the weather turned"
;; never replay each other's line; the situation bucket is the same one chat
;; uses (quest state + daypart + weather).
(define (react-key npc event)
  (learn-key npc
             (string->symbol (string-append "react-" (symbol->string event)))
             (quest-for-npc npc)))

;; Debug: the exact prompt a reaction would build, without running the model or
;; changing state. Acceptance uses it to prove the event, persona and situation
;; all reach the model input.
(define (game:debug-react-prompt event npc detail)
  (build-react-prompt (string->symbol npc) (string->symbol event)
                      (if (string? detail) detail "")))

;; (line source) — source = llm|cache|stub|fallback. Empty line means the
;; villager stays quiet (no bubble), never a broken one.
(define (game:react event npc detail)
  (let* ((n (string->symbol npc))
         (e (string->symbol event))
         (d (if (string? detail) detail ""))
         (key (react-key n e)))
    (cond (*react-line-hook* (list *react-line-hook* "stub"))
          ((learn-get key) (list (learn-get key) "cache"))
          ((not (ai-asks?)) (list "" "fallback"))
          (else
           (let ((line (generate-line (build-react-prompt n e d) (react-tokens))))
             (cond ((string=? line "") (list "" "fallback"))
                   (else (learn-put! key line) (list line "llm"))))))))

(define (game:debug-rumor target topic)
  (let ((r (rumor-for (string->symbol target) (topic-key topic))))
    (if r
        (list (symbol->string (car r)) (cadr r))
        '())))

;; Debug: seed the learned cache for one npc/topic at the current situation.
;; Used by acceptance to make rumor propagation deterministic without running
;; the model. This is the same cache a real turn writes.
(define (game:debug-learn npc topic line)
  (let* ((n (string->symbol npc))
         (t (topic-key topic))
         (text (if (string? line) line (symbol->string line))))
    (learn-put! (learn-key n t (quest-for-npc n)) text)
    #t))

(define (fallback-line npc topic)
  (or (table-ref (npc-fallback npc) topic) "……"))

;; ---- learned lines (cache) --------------------------------------------------
;; An LLM-generated line is proposed once, then it belongs to the village.
;; Each entry remembers the AI level it was made at (llm.scm tiers): the same
;; (npc, topic, quest-state, situation) at the same or a lower level replays it
;; without touching the model; a higher level regenerates and overwrites it.
;; The situation bucket keeps a sunny noon line from being replayed on a rainy
;; night — otherwise injecting weather into the prompt would not change any
;; reply once that topic had been cached. Per-minute time would make every turn
;; a miss, so it is bucketed into four parts of the day.
;; Returns (line source learned?): source ∈ "llm" | "cache" | "canned" | "fallback"
(define *learned* '())

(define (daypart hour)
  (cond ((< hour 6) 'night)
        ((< hour 12) 'morning)
        ((< hour 18) 'afternoon)
        ((< hour 22) 'evening)
        (else 'night)))

(define (learn-key npc t qid)
  (let* ((state (if qid (qstate-sym qid) 'not-offered))
         (now (clock-at *tick*))
         (situation (string-append (symbol->string (daypart (cadr now))) "-"
                                   (symbol->string (current-weather)))))
    (string-append (symbol->string npc) "/" (symbol->string t) "/"
      (cond ((eq? state 'completed) "2")
            ((eq? state 'accepted)  "1")
            (else "0"))
      "/" situation
      ;; The relationship is part of the bucket: the same topic must be written
      ;; again once the villager knows the player better, otherwise the tone
      ;; could never change and the injected {relation} line would be dead data.
      "/r" (relation-bucket npc))))

;; Cache values are (line . tier); a tier that does not serve the current
;; setting is treated as a miss, so the model may be asked again. A line stored
;; before the Chinese-only cleanup still gets sanitized on replay; an entry that
;; becomes empty counts as a miss instead of an empty reply.
(define (learn-get key)
  (let* ((hit (alist-get *learned* key))
         (line (and (pair? hit)
                    (string? (car hit))
                    (tier-serves? (cdr hit))
                    (strip-latin (car hit)))))
    (and line (not (string=? line "")) line)))

(define (learn-put! key line)
  (set! *learned* (alist-put *learned* key (cons line *ai-quality*))))

;; ---- rumors -----------------------------------------------------------------
;; A villager may retell a line another villager already said. Which pairs may
;; do that lives in data/rumor.scm; the wording is generated for the listener,
;; so this only selects (source . line) — never copies the source's voice.
;; The source lookup uses the same learned key (and therefore the same
;; quest-state / daypart / weather bucket) as a normal turn: a sunny line does
;; not travel into a rainy conversation, and a completed quest does not travel
;; back into the offered stage.
(define (rumor-for target topic)
  (let loop ((edges *rumor-edges*))
    (cond ((null? edges) #f)
          ((and (eq? (cadr (car edges)) target)
                (eq? (caddr (car edges)) topic))
           (let* ((src (car (car edges)))
                  (hit (learn-get (learn-key src topic (quest-for-npc src)))))
             (if hit (list src hit) (loop (cdr edges)))))
          (else (loop (cdr edges))))))

(define (rumor-prompt target topic)
  (let ((r (rumor-for target topic)))
    (if r
        (string-fill *rumor-template*
          (list (cons "{source}" (npc-display (car r)))
                (cons "{quote}" (cadr r))))
        "")))

;; Drop the cache so edited content is visible immediately after game:reload.
(define (reset-talk!)
  (set! *learned* '()))

;; A chat turn is one spoken line, never a paragraph. Quality still decides the
;; cache tier and gives the model room, but these caps keep the stream short too;
;; a rumor aside gets even less, so the listener just nods at what they heard.
(define (chat-token-cap)
  (cond ((eq? *ai-quality* 'low) 48)
        ((eq? *ai-quality* 'high) 80)
        (else 64)))

(define (rumor-token-cap)
  (cond ((eq? *ai-quality* 'low) 32)
        ((eq? *ai-quality* 'high) 48)
        (else 40)))

(define (turn-tokens rumor?)
  (min (quality-tokens) (if rumor? (rumor-token-cap) (chat-token-cap))))

(define (llm-line npc t qid prompt)
  (let* ((rumor (rumor-for npc t))
         ;; A retelling is its own line: without the source suffix, a reply the
         ;; listener cached before hearing the rumor would mask the new one.
         (key (if rumor
                  (string-append (learn-key npc t qid) "/r/"
                                 (symbol->string (car rumor)))
                  (learn-key npc t qid))))
    (let ((hit (learn-get key)))
      (cond (hit (list hit "cache" #t))
            ((not (ai-asks?))
             ;; off (or no model loaded): the canned village line answers.
             (list (fallback-line npc t) "canned" #f))
            (else
             (let ((l (generate-line prompt (turn-tokens rumor))))
               (cond ((string=? l "")
                      (list (fallback-line npc t) "fallback" #f))
                     (else
                      (learn-put! key l)
                      (list l "llm" #f)))))))))

(define (plain-line npc t)
  (list (fallback-line npc t) "canned" #f))

;; One conversational turn: canned path and LLM path share the same plumbing.
;; Return shape (all elements visible to the mechanism HUD):
;;   (reply quest-text carried learned? decision relation-label tier-up-note)
;; where decision =
;;   (topic intent verdict-status reason source model-desc prefill-tps decode-tps ai-quality).
(define (game:talk npc topic)
  (talk (string->symbol npc) topic))

(define (talk npc topic)
  (let* ((t (topic-key topic))
         (qid (quest-for-npc npc))
         ;; Taken before the intent is applied: a quest handed in this turn may
         ;; already push the counter over a tier, and the player should hear it
         ;; once, not twice.
         (rel-before (relation-tier npc))
         (quest-topic (and qid (or (eq? t 'quest) (eq? t 'give))))
         (intent (cond ((and quest-topic (eq? t 'quest)
                             (eq? (qstate-sym qid) 'not-offered)) 'accept)
                       ((and quest-topic (eq? t 'give)) 'give)
                       ((and quest-topic (eq? t 'quest)) 'talk)
                       (else 'chat)))
         (verdict (if qid (apply-intent-for qid intent) (cons 'ignored "")))
         (player-text
           (cond ((eq? intent 'accept) (qfield qid 'accept-text "……"))
                 ((and (eq? intent 'give) (eq? (car verdict) 'accepted))
                  (qfield qid 'give-text "……"))
                 ((or (eq? t 'quest) (eq? t 'give)) (or (table-ref *topic-utterances* 'work) "……"))
                 (else (or (table-ref *topic-utterances* t) "……"))))
         ;; Path 2: quest happenings stay canned (deterministic by design);
         ;; Path 3: village / work / plain chat goes through the learned cache,
         ;; then the LLM unless the AI level is off (llm-line handles both).
         (reply
           (cond ((and quest-topic (not (eq? (car verdict) 'ignored)))
                  ;; Quest milestones are scripted even without a model: the
                  ;; verdict must match the line ("rejected" can never say
                  ;; "I'll take it").
                  (list (canned-quest-line npc qid verdict) "canned" #f))
                 (quest-topic (plain-line npc t))
                 (else (llm-line npc t qid (build-prompt npc t player-text verdict qid)))))
         ;; llm-perf numbers only belong to a turn that actually ran the model.
         (perf (if (string=? (cadr reply) "llm")
                   (game:last-perf)
                   (list 0.0 0.0)))
         (prefill-perf (car perf))
         (decode-perf (cadr perf))
         ;; 打交道 counted after the reply, so a failed generation never moves
         ;; the counter (the same order quest.scm uses for its own state).
         (rel-gain (relation-gain! npc (table-ref *relation-gain* 'chat 1)))
         (rel-after (relation-tier npc))
         (rel-note (if (eq? rel-before rel-after) "" (relation-note rel-after npc))))
    (hist-add (or qid 'chat) npc *player-speaker* player-text)
    (hist-add (or qid 'chat) npc (npc-display npc) (car reply))
    ;; The 4th element drives the "📖 记住了" marker; the 5th is the HUD's
    ;; mechanism trace. Symbols become plain strings through the GDExtension.
    (list (car reply) (if qid (qtext qid) "") (ore-carried) (caddr reply)
          (list (symbol->string t)
                (symbol->string intent)
                (symbol->string (car verdict))
                (cdr verdict)
                (cadr reply)
                (if (string? *model-desc*) *model-desc* "")
                prefill-perf
                decode-perf
                (symbol->string *ai-quality*))
          ;; 5: the villager's tier now (name plate), 6: the tier-up line for the
          ;; message stack, "" when the turn did not cross a tier.
          (relation-label npc)
          rel-note)))

;; The LLM is told what happened (verdict), but the canonical line for quest
;; milestones is scripted — the same reason cutscenes are scripted.
;; Accepted milestones use the current stage's `say` line from quest data;
;; rejected milestones use the current stage's `say-reject` line. The speaker
;; prefix is the giver's display name, not a literal.
(define (canned-quest-line npc qid verdict)
  (let ((stage (qcur qid))
        (prefix (string-append (npc-display npc) "：")))
    (cond ((eq? (car verdict) 'accepted)
           (string-append prefix (or (table-ref stage 'say) "")))
          ((eq? (car verdict) 'rejected)
           (string-append prefix (or (table-ref stage 'say-reject) "")))
          (else (fallback-line npc 'work)))))

;; ---- save slots -------------------------------------------------------------
(register-save-slot! 'learned (lambda () *learned*)
  (lambda (v) (set! *learned* v)) '())
