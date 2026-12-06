;; main.scm — The Ford (渡口) game logic: module manifest.
;;
;; Layer rule (plan_oss_edu_game.md section 3.1):
;;   Godot is presentation and world queries: rendering, input, collision,
;;   pathfinding, UI.
;;   Scheme is the scheduling layer: quest state, NPC schedules, dialogue and
;;   everything that feeds the LLM. It never duplicates world geometry; when it
;;   needs walkability or a path it asks Godot through the bridge.
;;   The LLM turns topics into NPC lines. It proposes; Scheme decides.
;;
;; API used by scripts/game_bridge.gd (defined in the modules below):
;;   game:set-model-path path   (llm.scm)
;;   game:set-ai-quality level  (llm.scm) off|low|medium|high; returns engine-info
;;   game:boot                  (llm.scm)
;;   game:npc-ids               (npcs.scm)
;;   game:topics npc-id         (talk.scm)
;;   game:greet npc-id          (talk.scm)
;;   game:take item-type        (inventory.scm) put one thing into the bag
;;   game:consume item-type     (consumable.scm) eat food: (ok? hp healed reason)
;;   game:talk npc-id topic     (talk.scm)
;;   game:tick                  (time.scm) advance one tick, returns game:status
;;   game:debug-set-time        (gm.scm) jump the clock, returns game:status
;;   game:debug-advance         (gm.scm) advance N minutes, returns game:status
;;   game:debug-set-weather     (gm.scm) pin/clear weather, returns game:status
;;   game:status                (here) quest text + ore carried + clock + weather
;;   game:quests                (quest.scm) xp + completions + quest log rows + growth
;;   game:debug-xp n            (progress.scm) deterministic xp (GM/acceptance)
;;   game:quest-target id       (quest.scm) E interaction advances a target objective
;;   game:people                (here) id + current anchor + activity per npc
;;   game:gm-plan text          (gm.scm) LLM turns free text into one GM command
;;   game:reload                (here) re-read data files, reset state
;;   game:register-entities     (entities.scm) replace the per-map entity registry
;;   game:use actor target      (rules.scm) F verb: tool on target, returns effects
;;   game:handle actor target   (rules.scm) E verb on a sign/chest, returns effects
;;   game:bag                   (inventory.scm) bag rows + equipped hand-slot tool
;;   game:equip item-type       (inventory.scm) put a carried tool in the hand slot
;;   game:unequip               (inventory.scm) empty the hand slot (tool stays in bag)
;;   game:container id          (containers.scm) open container view, or #f
;;   game:transfer id from item all  (containers.scm) move a stack to the other side
;;   game:close-container id    (containers.scm) dismiss the container panel
;;   game:recipes station       (craft.scm) station name + recipe rows for the panel
;;   game:craft recipe station  (craft.scm) consume makeup, add the product
;;   game:commissions           (commission.scm) board day + rows
;;   game:commission-accept id  (commission.scm) take today's job
;;   game:commission-claim id   (commission.scm) deliver items, pay out
;;   game:commission-drop id    (commission.scm) give an accepted job back
;;   game:coins                 (economy.scm) the coin purse, for the HUD
;;   game:shop npc-id           (economy.scm) shop title + price rows for one villager
;;   game:buy / game:sell npc-id type n (economy.scm) pay / earn, with bag checks
;;   game:economy-audit         (economy.scm) prove buy→craft→sell never pays
;;   game:debug-coins n         (economy.scm) deterministic coins (GM/acceptance)
;;   game:gifts npc-id          (gift.scm) bag rows + villager's taste for the panel
;;   game:give npc-id item-id   (gift.scm) give one item: bag + 熟识度 only
;;   game:debug-gift-reset      (gift.scm) clear the day ledger (GM/acceptance)
;;   game:drain-effects         (rules.scm) effects queued by tick hooks
;;   game:hp                    (combat.scm) player (hp max-hp down?) for hearts
;;   game:creature-bite c t     (combat.scm) a creature bites a target via the rules
;;   game:creature-body type    (types.scm) (speed sight leash reach cooldown name) for a species
;;   game:creature-stats type level affix (creature_level.scm) derived (hp atk xp drop name speed%)
;;   game:debug-hurt n          (combat.scm) deterministic damage (GM/acceptance)
;;   game:story-place place     (story.scm) nearest named anchor, gates story beats
;;   game:story-status          (story.scm) facts + place + last beat for the HUD
;;   game:narrate beat title lines (talk.scm) one closing narration line + source
;;   game:debug-set-narrate-line line (talk.scm) stub narration for acceptance
;;   game:react event npc detail  (talk.scm) one spontaneous line + source
;;   game:life                  (life.scm) today's village event + source + cast
;;   game:relation npc-id        (relation.scm) (count label hint) for one villager
;;   game:relations             (relation.scm) (id display count label) per villager
;;   game:debug-set-relation id n (relation.scm) put a villager at a counter (GM)
;;   game:debug-set-life-line line (life.scm) stub today's event for acceptance
;;   game:debug-life-prompt     (life.scm) the event prompt, without running the model
;;   game:debug-react-prompt event npc detail (talk.scm) the reaction prompt, no model
;;   game:debug-set-react-line line (talk.scm) stub reaction for acceptance
;;   game:debug-tidy text          (llm.scm) deterministic one-line cleanup used by turns
;;   game:debug-rumor t topic   (talk.scm) what target would hear from the rumor channel
;;   game:debug-learn n t line  (talk.scm) seed learned cache at the current situation
;;   game:debug-map-title id    (map-text.scm) cached generated place name + source
;;   game:debug-set-map-title id title (map-text.scm) stub a place name for acceptance
;;   game:debug-map-title-prompt id (map-text.scm) the prompt, without running the model
;;   game:debug-gen-map-title id (map-text.scm) generate now, for a model smoke test
;;   game:save path host        (save.scm) write a `table`-DSL Scheme source save
;;   game:peek-save path        (save.scm) read the host slot without applying state
;;   game:load path             (save.scm) load that source, returns (ok status)
;;
;; Playable without a model: when *use-llm* is #f every NPC falls back to
;; a placeholder reply, and the quest still completes end to end.
;;
;; Modules (each may be read on its own; require caches by module name):
;;   data/world.scm   world parameters (seed, start, startHour, params)
;;   data/types.scm   is-a type hierarchy (actor/…, item/…, fixture/…), is-a
;;   data/maps.scm    map-level names: anchors, portals, zone, music, npc roster
;;   data/catalog.scm asset path mapping: characters, music, sfx, items
;;   data/dialogue.scm shared talk text: topic labels, utterances, prompt template
;;   data/rumor.scm    which line may be retold by which villager, and how
;;   data/life-events.scm  daily village event: place whitelist, prompt, fallback
;;   data/quests.scm  quest definitions: objectives + stages + rewards (plot chains)
;;   data/quest-templates.scm  side-quest pool: one row per one-off job
;;   data/commissions.scm  notice-board pool: repeating daily jobs + rewards
;;   data/economy.scm  item base prices, shop lists, discount tiers, start coins
;;   data/gifts.scm    villager tastes + gift gains (item families come from tags)
;;   data/progress.scm  growth curve: xp threshold -> level / max hp / swing power
;;   data/creature-levels.scm  wild creature level curve + affix multipliers
;;   data/people.scm  roster: names, personas, canned lines, schedules (see npcs.scm)
;;   data/rules.scm   rule table: host selector + condition tree + effect list
;;   data/story.scm   story beats, facts and invariants (three-act narrative)
;;   util.scm   data DSL (table/table-ref) + string/list helpers, alists
;;   entities.scm runtime registry: id -> (type hp tags props); transforms keep props
;;   inventory.scm item stacks: counts, slot capacity, hand equipment slot
;;   consumable.scm on-use effects from type props (food heals; bag + hp only)
;;   containers.scm container contents: slots, transfers, panel view
;;   craft.scm  station crafting: recipes derived from types, bag checks
;;   rules.scm  event dispatch: specificity, condition tree, effect ops, tick stages
;;   llm.scm    optional scmllama plumbing, prompt output cleanup, streaming
;;   gm.scm     optional debug module: deterministic clock/weather, NL->command
;;   npcs.scm   npc lookups (display/persona/lines/schedule) over data/people.scm
;;   quest.scm  multi-quest state machine, objectives, rewards/xp, history
;;   progress.scm  player growth: xp -> level -> max hp / swing power
;;   time.scm   clock + weather: tick counter, calendar, seeded weather, PRNG
;;   life.scm   today's village event: deterministic cast, one line per day
;;   relation.scm  how well the player knows each villager: counter -> tier
;;   economy.scm   coin purse, shop trades, discount, no-arbitrage audit
;;   gift.scm   one gift per villager per day: bag item → 熟识度, no other state
;;   talk.scm   topic menu, greetings, prompt building, learned lines
;;   story.scm  story/fact engine: when -> say/fact/scene, seen.*, invariants
;;   save.scm   snapshot / restore of run-time state (host writes it to disk)
;;
;; The village map/NPC placement is authored in Godot (scenes/world.tscn);
;; Scheme only owns game state.

(require "game.util")
(require "game.data.world")
(require "game.data.types")
(require "game.data.maps")
(require "game.data.creature-levels")
(require "game.data.mod")
(require "game.mapgen")
(require "game.data.catalog")
(require "game.data.dialogue")
(require "game.data.map-text")
(require "game.data.reactions")
(require "game.data.rumor")
(require "game.data.quests")
(require "game.data.commissions")
(require "game.data.economy")
(require "game.data.gifts")
(require "game.time")
(require "game.llm")
(require "game.map-text")
(require "game.npcs")
(require "game.progress")
(require "game.creature-level")
(require "game.quest")
(require "game.commission")
(require "game.story")
(require "game.life")
(require "game.relation")
(require "game.economy")
(require "game.gift")
(require "game.talk")
(require "game.entities")
(require "game.rules")
(require "game.mod")
(require "game.combat")
(require "game.consumable")
(require "game.containers")
(require "game.craft")
(require "game.data.rules")
;; Optional hook for test-only modules to re-register dev state after a data
;; reload wipes it. Production leaves this #f. Defined before the optional
;; modules so they can set it while main.scm is still loading.
(define *after-reload-hook* #f)

; Optional debug module (see gm.scm). Remove this line and the file to ship
; without the GM console; nothing else references it.
(require "game.gm")
; Optional TEST-ONLY module (lives with acceptance scripts): stub patches,
; test target and dev probes. Delete this line, acceptance/mod_debug.scm and
; scripts/gm/ to ship a build whose rules and lines come only from the LLM.
(require "acceptance.mod_debug")
;; Loaded last: the snapshot touches every state module above.
(require "game.save")

;; ---- aggregated status -------------------------------------------------------
;; (quest-text carried day hour minute weather) — one reply feeds the whole HUD.

(define (game:status)
  (append (list (quest-text) (ore-carried)) (time-status)))

;; ---- npc schedules -----------------------------------------------------------
;; (id anchor activity) per villager at the current clock hour. Anchor names are
;; "map:anchor" strings; Godot resolves them to pixel positions. Deciding who is
;; where stays here; walking the body is the presentation layer's job.

(define (game:people)
  (let* ((now (clock-at *tick*))
         (hour (cadr now)))
    (map (lambda (npc)
           (let ((plan (npc-plan npc hour)))
             ;; 4th element: 熟识度 label. The status panel shows it next to the
             ;; schedule; the walking code keeps reading 0..2 as before.
             (list (symbol->string npc) (car plan) (cadr plan)
                   (relation-label npc))))
         *npcs*)))

;; ---- dev hot reload ----------------------------------------------------------
;; Forget every data module, read it again, then reset quest, talk and time state.
;; Editing a line in data/*.scm takes effect on the next turn, no restart.
;; Order matters: dialogue defines *default-topics* which quests appends to.

(define *data-modules*
  '("game.data.world"
    "game.data.types"
    "game.data.progress"
    "game.data.creature-levels"
    "game.data.maps"
    "game.data.catalog"
    "game.data.dialogue"
    "game.data.map-text"
    "game.data.reactions"
    "game.data.rumor"
    "game.data.life-events"
    "game.data.relations"
    "game.data.quest-templates"
    "game.data.quests"
    "game.data.commissions"
    "game.data.economy"
    "game.data.gifts"
    "game.data.people"
    "game.data.rules"
    "game.data.mod"
    "game.data.story"))

(define (reload-modules! mods)
  (when (not (null? mods))
    (require-clear! (car mods))
    (require (car mods))
    (reload-modules! (cdr mods))))

(define (game:reload)
  ;; re-requiring maps.scm re-runs (define *current-map* 'village), so save
  ;; and restore the map the player is actually on; otherwise portals on the
  ;; current map stop resolving after a hot reload.
  (let ((saved-map *current-map*))
    (reload-modules! *data-modules*)
    (set! *current-map* saved-map)
    ;; Re-requiring maps.scm resets its story-hook; the story engine itself is
    ;; not reloaded, so re-install the same predicate for gated doors.
    (set! *portal-gate* portal-gate-open?))
  (rebuild-rules!)
  (reset-effects!)
  (report-schedule-problems)
  (progress:reset!)
  (reset-quest!)
  (reset-commissions!)
  ;; Coins are run-time state like the bag: a hot reload starts a fresh purse.
  (reset-economy!)
  (reset-talk!)
  ;; Today's village event belongs to this boot's data set (place names and the
  ;; day it was made for); a reload forgets it and asks again.
  (reset-life!)
  ;; 熟识度 is run-time state: a reload is a fresh boot, like the bag.
  (reset-relations!)
  ;; Gifting days belong to that same counter: a reload forgets who was paid.
  (reset-gifts!)
  ;; Place names belong to this boot's data set; reload forgets them.
  (reset-map-text!)
  ;; Story facts depend on quest state and the clock, so reset after those;
  ;; a reload is a fresh boot and every beat becomes eligible again.
  (reset-story!)
  (reset-time!)
  ;; A hot reload is "boot again": the bag is run-time state, so the player
  ;; starts empty instead of keeping items from the previous data set.
  (bag-empty!)
  ;; So are container contents — an emptied chest refills on a fresh boot.
  ;; (Map travel keeps them; only a reload returns the world to its start.)
  (reset-containers!)
  ;; Entities are run-time state too. A stump (or an emptied chest) from the
  ;; previous session must not survive: Godot re-registers the authored scene
  ;; right after this call, repopulating the registry with starting values.
  (reset-entities!)
  (if *after-reload-hook* (*after-reload-hook*))
  (game:status))
