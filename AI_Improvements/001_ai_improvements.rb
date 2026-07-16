# =============================================================================
# AI Improvements — Corrección de spam de status y hazards ya activos
# =============================================================================
# Propósito: capa de seguridad para entrenadores que tienen ScoreMoves pero NO
# PredictMoveFailure. Para entrenadores CON PredictMoveFailure, los handlers de
# MoveFailureCheck y MoveFailureAgainstTargetCheck ya manejan estos casos:
# devuelven MOVE_FAIL_SCORE antes de que pbGetMoveScore ejecute los handlers de
# GeneralMoveScore/GeneralMoveAgainstTargetScore, por lo que este plugin no
# interfiere con su flujo.
# =============================================================================

module AIImprovements
  # Function codes de movimientos puros que infligen estado primario permanente.
  # Excluye ConfuseTarget/AttractTarget: la confusión y la atracción son estados
  # volátiles almacenados en effects[], no en target.status. Un objetivo paralizado
  # (status != :NONE) PUEDE ser confundido simultáneamente, así que no deben
  # penalizarse.
  STATUS_INFLICTING_CODES = [
    # Sueño
    "SleepTarget", "SleepTargetIfUserDarkrai",
    "SleepTargetChangeUserMeloettaForm", "SleepTargetNextTurn",
    # Veneno / Veneno severo
    "PoisonTarget", "BadPoisonTarget",
    "PoisonTargetLowerTargetSpeed1",
    "PoisonTargetRemoveUserBindingAndEntryHazards",
    # Parálisis
    "ParalyzeTarget", "ParalyzeTargetIfNotTypeImmune",
    "ParalyzeTargetAlwaysHitsInRain",
    "ParalyzeTargetAlwaysHitsInRainHitsTargetInSky",
    # Quemadura
    "BurnTarget", "BurnTargetAlwaysHitsInRain",
    # Congelación
    "FreezeTarget", "FreezeTargetSuperEffectiveAgainstWater",
    "FreezeTargetAlwaysHitsInHail"
  ].freeze
end

# =============================================================================
# Handler A: no infligir estado primario a un objetivo que ya tiene uno
# =============================================================================
# Los MoveEffectAgainstTargetScore de status (BurnTarget, PoisonTarget, etc.)
# comprueban pbCanXXX? internamente, pero cuando falla se caen al `next score`
# final en lugar de `next useless_score`. Esto devuelve MOVE_BASE_SCORE en lugar
# de MOVE_USELESS_SCORE para trainers sin PredictMoveFailure.
# Este handler corrige ese hueco: si el objetivo ya tiene cualquier estado, el
# movimiento no puede infligir uno nuevo y se penaliza fuertemente.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:no_infligir_status_a_objetivo_ya_statuseado,
  proc { |score, move, user, target, ai, battle|
    # Solo aplica a movimientos de estado puros (no movimientos de daño con
    # efecto secundario de estado, que ya quedan sin bonus por pbCanXXX? = false
    # y son útiles igualmente por su daño base).
    next score unless move.statusMove?

    # Caso especial: GiveUserStatusToTarget (ej. Psycho Shift).
    # Penalizar SOLO si se cumplen AMBAS condiciones:
    #   1) target.status != :NONE → el objetivo no puede recibir el estado
    #   2) user.status != :NONE  → hay un estado que transferir
    # Si user.status == :NONE, el move ya falla por su propio MoveFailureCheck
    # (user.status == :NONE en 003_AI_MoveEffects_BattlerOther.rb:541). No
    # duplicar esa lógica aquí, y no penalizar si el usuario no tiene estado.
    if move.function_code == "GiveUserStatusToTarget"
      if target.status != :NONE && user.status != :NONE
        # Ambas condiciones: el objetivo no puede recibir el estado transferido
        # y el movimiento fallaría por completo (sin curar al usuario en Gen 8+).
        next Battle::AI::MOVE_USELESS_SCORE
      end
      next score
    end

    # Para el resto de movimientos de estado primario: si el objetivo ya tiene
    # cualquier estado, el movimiento no puede aplicar uno nuevo — es inútil.
    if AIImprovements::STATUS_INFLICTING_CODES.include?(move.function_code) &&
       target.status != :NONE
      next Battle::AI::MOVE_USELESS_SCORE
    end

    next score
  }
)

# =============================================================================
# Handler B: no usar hazards de entrada ya colocados al máximo
# =============================================================================
# ALCANCE: Exclusivo para entrenadores SIN PredictMoveFailure.
# Cuando PredictMoveFailure está activo → caso (a): MoveFailureCheck devuelve
# true en pbPredictMoveFailure (línea 38, 005_AI_ChooseMove.rb), la puntuación
# se fija en MOVE_FAIL_SCORE y se llama a `next` — pbGetMoveScore nunca se
# ejecuta, por lo que este handler nunca corre para esos entrenadores.
#
# LIMITACIÓN para Spikes/ToxicSpikes en capas máximas (sin PredictMoveFailure):
# MoveEffectScore tiene un nil crash en esas condiciones (ver nota al final).
# El crash es silenciado por PBDebug.logonerr antes de que este handler ejecute,
# por lo que Handler B no puede corregirlo. Sí funciona correctamente para
# StealthRock y StickyWeb (sus MoveEffectScore no tienen indexación de array).
Battle::AI::Handlers::GeneralMoveScore.add(:no_hazard_ya_al_maximo,
  proc { |score, move, user, ai, battle|
    opp = user.pbOpposingSide
    case move.function_code
    when "AddSpikesToFoeSide"
      # Máx 3 capas. MoveEffectScore usa [10,7,5][capas]; nil en capas=3.
      # Este handler actúa como redundancia si MoveEffectScore llega hasta aquí.
      next Battle::AI::MOVE_USELESS_SCORE if opp.effects[PBEffects::Spikes] >= 3
    when "AddToxicSpikesToFoeSide"
      # Máx 2 capas. MoveEffectScore usa [8,5][capas]; nil en capas=2.
      # Misma limitación que Spikes.
      next Battle::AI::MOVE_USELESS_SCORE if opp.effects[PBEffects::ToxicSpikes] >= 2
    when "AddStealthRocksToFoeSide"
      # Booleano. MoveEffectScore usa 10 * reservas (sin array); sin nil issue.
      # Handler B es plenamente efectivo aquí para trainers sin PredictMoveFailure.
      next Battle::AI::MOVE_USELESS_SCORE if opp.effects[PBEffects::StealthRock]
    when "AddStickyWebToFoeSide"
      # Booleano. MoveEffectScore usa 8 * reservas (sin array); sin nil issue.
      # Handler B es plenamente efectivo aquí.
      next Battle::AI::MOVE_USELESS_SCORE if opp.effects[PBEffects::StickyWeb]
    end
    next score
  }
)

# =============================================================================
# BUG DEL CORE DETECTADO — Recomendado reportar/parchear por separado
# =============================================================================
# Archivo: Data/Scripts/022_AI MoveEffects/001_AI_MoveEffects_Misc.rb
#
# Línea 422 (MoveEffectScore de AddSpikesToFoeSide):
#   multiplier = [10, 7, 5][user.pbOpposingSide.effects[PBEffects::Spikes]]
#   score += [multiplier * foe_reserves.length, 30].min
# Cuando Spikes tiene 3 capas (máximo), el índice 3 en [10, 7, 5] devuelve nil.
# Si foe_reserves no está vacío, `nil * n` lanza NoMethodError. PBDebug.logonerr
# atrapa la excepción y el movimiento queda con MOVE_BASE_SCORE en lugar de
# MOVE_USELESS_SCORE, permitiendo que la IA lo siga usando.
#
# Línea 453 (MoveEffectScore de AddToxicSpikesToFoeSide):
#   multiplier = [8, 5][user.pbOpposingSide.effects[PBEffects::ToxicSpikes]]
# Misma situación cuando ToxicSpikes tiene 2 capas (máximo).
#
# Fix mínimo sugerido para el core (NO aplicado aquí, política de no tocar core):
#   Opción A — ampliar los arrays: [10, 7, 5, 0] y [8, 5, 0]
#   Opción B — añadir guard antes de la línea multiplier:
#     next Battle::AI::MOVE_USELESS_SCORE if opp.effects[PBEffects::Spikes] >= 3
# =============================================================================

# =============================================================================
# Fix #2 — Bonos planos sin contexto de stats/rol
# =============================================================================

module AIImprovements
  # Umbrales de HP para penalizar movimientos de estado con target agonizante
  STATUS_HP_BAJO        = 25  # % de HP — penalización moderada
  STATUS_HP_CRITICO     = 15  # % de HP — movimiento inútil
  PENALIZACION_HP_BAJO  = 15  # puntos a restar al score en umbral bajo
  RESIDUAL_PENALIZACION = 8   # puntos a restar al score por status redundante

  # Subset de STATUS_INFLICTING_CODES: solo movimientos puros de veneno/quemadura.
  # Excluye parálisis, sueño y congelación (distintas dinámicas de valor por HP).
  POISON_BURN_PURE_CODES = [
    "PoisonTarget", "PoisonTargetLowerTargetSpeed1",
    "PoisonTargetRemoveUserBindingAndEntryHazards",
    "BadPoisonTarget",
    "BurnTarget", "BurnTargetAlwaysHitsInRain"
  ].freeze
end

# =============================================================================
# Handler C: status inútil con HP bajo del target
# =============================================================================
# El core ya escala PoisonTarget de forma continua con HPAware:
#   poison_score = 8 * target.hp / target.totalhp
# Este handler añade umbrales duros para casos extremos, y extiende la lógica
# a BurnTarget (que no tiene ninguna escala por HP en el core).
#
# Requiere skill flag HPAware — sin él, la IA no conoce el HP actual del target
# y aplicar umbrales de HP violaría el sistema de niveles de skill del engine.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:status_inutil_target_bajo_hp,
  proc { |score, move, user, target, ai, battle|
    next score unless ai.trainer.has_skill_flag?("HPAware")
    next score unless move.statusMove?
    next score unless AIImprovements::POISON_BURN_PURE_CODES.include?(move.function_code)
    # Excepción: si el user no tiene ningún movimiento de daño disponible, el
    # status puede ser la única opción viable — no penalizar.
    tiene_danio = false
    user.battler.eachMoveWithIndex { |m, _i| tiene_danio = true if m.damagingMove? }
    next score unless tiene_danio
    hp_pct = target.hp.to_f / target.totalhp * 100
    next Battle::AI::MOVE_USELESS_SCORE if hp_pct < AIImprovements::STATUS_HP_CRITICO
    score -= AIImprovements::PENALIZACION_HP_BAJO if hp_pct < AIImprovements::STATUS_HP_BAJO
    next score
  }
)

# =============================================================================
# Handler D: status redundante con daño residual ya activo
# =============================================================================
# Penaliza intentar envenenar/quemar un target que ya acumula daño residual
# de múltiples fuentes (LeechSeed + quemadura/veneno), donde el valor añadido
# de un source residual adicional es marginal.
#
# "Solo status residual (burn/poison) sin LeechSeed" queda intencionalmente
# sin penalizar aquí — ese caso (target.status != :NONE) ya está cubierto por
# Handler A (:no_infligir_status_a_objetivo_ya_statuseado), que devuelve
# MOVE_USELESS_SCORE antes de que este handler aporte cualquier penalización.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:status_redundante_con_residual,
  proc { |score, move, user, target, ai, battle|
    next score unless move.statusMove?
    next score unless AIImprovements::POISON_BURN_PURE_CODES.include?(move.function_code)
    tiene_leech        = target.effects[PBEffects::LeechSeed] >= 0
    tiene_status_resid = [:POISON, :BURN].include?(target.status)
    # Excepción: solo LeechSeed sin status → envenenar/quemar añade una segunda
    # fuente de daño pasivo con valor estratégico real, no penalizar.
    next score if tiene_leech && !tiene_status_resid
    # Penalización moderada cuando hay LeechSeed y status residual simultáneos.
    score -= AIImprovements::RESIDUAL_PENALIZACION if tiene_leech && tiene_status_resid
    next score
  }
)

# =============================================================================
# Fix #3 — Diminishing returns en movimientos de subida de estadísticas
# =============================================================================

module AIImprovements
  # Handler E — diminishing returns CONSCIENTE DEL INCREMENTO.
  # Dos tablas distintas indexadas por el stage actual del user (0..5).
  # El stage 6 lo gestiona el core (clamp del increment + pbCanRaiseStatStage?).
  #
  # Tabla +2/+3: el core NO penaliza estos (su -10 plano es solo para
  # increment == 1), así que aplicamos la tabla completa desde stage 2.
  BOOST_PENALIZACION_PLUS2_POR_STAGE = [0, 0, 10, 10, 22, 22].freeze
  #
  # Tabla +1: el core YA resta -10 plano a stages >= 2 (solo ATK/DEF/SpA/SpD).
  # Para no doble-penalizar, solo añadimos extra en stages 4-5 (zona donde el
  # -10 plano del core se queda corto).
  BOOST_PENALIZACION_PLUS1_POR_STAGE = [0, 0, 0, 0, 12, 12].freeze

  # Handler F — bonus contextual (requiere HPAware)
  BOOST_BONUS_HP_ALTO    = 8    # user HP > 70%
  BOOST_BONUS_VELOCIDAD  = 6    # user más rápido que el rival
  BOOST_BONUS_RIVAL_BAJO = 6    # rival HP < 50%
  BOOST_BONUS_MAXIMO     = 15   # techo del bonus acumulado

  # Function codes que suben stat stages del PROPIO user (no crit rate, no aliados,
  # no target). El guard por este set DEBE ir antes de tocar move.move.statUp:
  # statUp solo existe como attr_reader en estas clases de boost; llamarlo en otro
  # move lanzaría NoMethodError.
  BOOST_USER_STAT_CODES = %w[
    RaiseUserAttack1 RaiseUserAttack2 RaiseUserAttack3
    RaiseUserDefense1 RaiseUserDefense1CurlUpUser RaiseUserDefense2 RaiseUserDefense3
    RaiseUserSpAtk1 RaiseUserSpAtk2 RaiseUserSpAtk3
    RaiseUserSpDef1 RaiseUserSpDef1PowerUpElectricMove RaiseUserSpDef2 RaiseUserSpDef3
    RaiseUserSpeed1 RaiseUserSpeed2 RaiseUserSpeed2LowerUserWeight RaiseUserSpeed3
    RaiseUserAccuracy1 RaiseUserAccuracy2 RaiseUserAccuracy3
    RaiseUserEvasion1 RaiseUserEvasion2 RaiseUserEvasion2MinimizeUser RaiseUserEvasion3
    RaiseUserAtkDef1 RaiseUserAtkDefSpd1 RaiseUserAtkDefAcc1
    RaiseUserAtkSpAtk1 RaiseUserAtkSpAtk1Or2InSun
    RaiseUserAtkSpd1 RaiseUserAtkSpd1RemoveEntryHazardsAndSubstitutes
    RaiseUserAtk1Spd2 RaiseUserAtkAcc1
    RaiseUserDefSpDef1 RaiseUserSpAtkSpDef1
    RaiseUserSpAtkSpDef1CureStatus RaiseUserSpAtkSpDefSpd1
    RaiseUserMainStats1 RaiseUserMainStats1LoseThirdOfTotalHP RaiseUserMainStats1TrapUserInBattle
    RaiseUserAtkSpAtkSpeed2LoseHalfOfTotalHP
    MaxUserAttackLoseHalfOfTotalHP
    RaiseUserStatDependingOnCommander1
    LowerUserDefSpDef1RaiseUserAtkSpAtkSpd2
    RaisePlusMinusUserAndAlliesAtkSpAtk1 RaisePlusMinusUserAndAlliesDefSpDef1
  ].freeze
end

# =============================================================================
# Handler E: diminishing returns en boosts del user
# =============================================================================
# Penaliza seguir subiendo un stat ya alto. Es consciente del incremento del
# movimiento (lee la cantidad de subida de cada par de statUp):
#   - +2/+3 → tabla completa desde stage 2 (el core no toca estos).
#   - +1    → solo extra en stages 4-5 (el core ya resta -10 plano en 2-3).
# Toma la penalización máxima entre todos los stats que sube (el peor gobierna).
# statUp y statDown son arrays separados: aquí solo llegan subidas, no hace falta
# filtrar bajadas. El stage 6 lo gestiona el core (clamp del increment).
Battle::AI::Handlers::GeneralMoveScore.add(:boost_con_diminishing_returns,
  proc { |score, move, user, ai, battle|
    next score unless AIImprovements::BOOST_USER_STAT_CODES.include?(move.function_code)
    stat_ups = move.move.statUp
    next score if stat_ups.nil? || stat_ups.empty?
    max_penalty = 0
    stat_ups.each_slice(2) do |stat, inc|
      stage = (user.stages[stat] || 0).clamp(0, 5)   # stage 6 lo gestiona el core
      table = (inc >= 2) ? AIImprovements::BOOST_PENALIZACION_PLUS2_POR_STAGE
                         : AIImprovements::BOOST_PENALIZACION_PLUS1_POR_STAGE
      max_penalty = [max_penalty, table[stage]].max
    end
    score -= max_penalty
    next score
  }
)

# =============================================================================
# Handler F: bonus contextual para hacer setup cuando es favorable
# =============================================================================
# Premia hacer setup (boost) cuando la situación lo favorece: HP alto, más rápido
# que el rival, o rival agonizante. Solo actúa con los stats aún bajos (stage <= 1)
# para no acumular bonus sobre un Pokémon ya boosteado.
#
# Se registra en GeneralMoveScore (NO en GeneralMoveAgainstTargetScore): los
# movimientos de auto-boost (BOOST_USER_STAT_CODES) apuntan al USUARIO, no a un
# rival, así que pbGetMoveScores los puntúa por la rama "sin objetivo" y NUNCA
# invoca los handlers GeneralMoveAgainstTargetScore. Registrarlo allí lo dejaba
# como código muerto (no se ejecutaba jamás). Para acceder al rival sin `target`
# usamos el utilitario del core each_foe_battler (021_AI/008_AI_Utilities.rb), que
# devuelve los AIBattler del lado contrario omitiendo debilitados; en singles es el
# único activo rival.
# Requiere HPAware: sin ese flag la IA no conoce el HP real y aplicar estos
# umbrales violaría el sistema de niveles de skill del engine.
Battle::AI::Handlers::GeneralMoveScore.add(:boost_contextual_favorable,
  proc { |score, move, user, ai, battle|
    next score unless ai.trainer.has_skill_flag?("HPAware")
    next score unless AIImprovements::BOOST_USER_STAT_CODES.include?(move.function_code)
    stat_ups = move.move.statUp
    next score if stat_ups.nil? || stat_ups.empty?
    # Solo actuar cuando todos los stats que sube están aún bajos (stage <= 1).
    next score unless stat_ups.each_slice(2).all? { |stat, _inc| (user.stages[stat] || 0) <= 1 }
    # Rival activo del lado contrario (primero no debilitado; en singles, el único).
    rival = nil
    ai.each_foe_battler(user.idxOwnSide) { |b, _i| rival ||= b }
    next score if rival.nil?
    bonus = 0
    bonus += AIImprovements::BOOST_BONUS_HP_ALTO    if user.hp.to_f / user.totalhp > 0.70
    bonus += AIImprovements::BOOST_BONUS_VELOCIDAD  if user.faster_than?(rival)
    bonus += AIImprovements::BOOST_BONUS_RIVAL_BAJO  if rival.hp.to_f / rival.totalhp < 0.50
    score += [bonus, AIImprovements::BOOST_BONUS_MAXIMO].min
    next score
  }
)

# =============================================================================
# Fix #4 — Choice item bloqueado en movimiento inefectivo
# =============================================================================

module AIImprovements
  # Umbral de daño residual del movimiento bloqueado por un Choice item.
  # Si el movimiento al que el Pokémon está forzado golpea al rival actual por
  # menos de este % de su HP TOTAL, se considera inefectivo (inmunidad por tipo
  # ×0, inmunidad por habilidad, o resistido hasta ser casi inútil) y se hunde
  # su score para inducir el switch. Ajustable; rango razonable 8-10.
  CHOICE_LOCK_DANIO_MINIMO_PCT = 10
end

# =============================================================================
# Handler G: choice-lock en movimiento inefectivo → inducir switch
# =============================================================================
# PROBLEMA (bug conocido del motor original y de Essentials): un Pokémon de la
# IA bloqueado por un Choice item (o Gorilla Tactics) en un movimiento que no
# afecta al rival actual repite ese movimiento sin valor turno tras turno, sin
# reconsiderar el cambio. Cuando hay choice-lock, pbCanChooseMove? filtra todos
# los demás movimientos, así que pbGetMoveScores SOLO puntúa el bloqueado: la IA
# literalmente no tiene otra opción de ataque.
#
# MECANISMO (Vía B — sin tocar el core): hundimos el score del movimiento
# bloqueado-inefectivo a MOVE_USELESS_SCORE. El core ya tiene un fallback de
# switch forzado en pbChooseMove (005_AI_ChooseMove.rb:352-368): si el mejor
# score es <= MOVE_USELESS_SCORE, llama a pbChooseToSwitchOut(true). Así
# reutilizamos un mecanismo previsto en vez de añadir lógica de switch nueva.
#
# Se usa GeneralMoveScore (no GeneralMoveAgainstTargetScore) a propósito: este
# handler corre el último, en pbGetMoveScore:290, después del modificador de
# function-code y de :predicted_damage, así que el suelo no puede ser revertido
# al alza por modificadores posteriores. ai.target ya está montado en ese punto
# (set_up_move_check_target se llamó en el bucle de targets); en singles es el
# rival actual, y rough_damage lo usa internamente vía @ai.target.
#
# INMUNIDAD vs RESISTENCIA — por qué un único umbral (dmg < umbral) basta y NO
# duplica al core:
#   - Con PredictMoveFailure: un movimiento INMUNE ya retorna MOVE_FAIL_SCORE (20)
#     en pbGetMoveScore:268, ANTES de que este handler corra → nunca lo vemos.
#     Solo nos llega el caso de resistencia/daño bajo no nulo → lo hundimos.
#   - Sin PredictMoveFailure (p.ej. AntiPredictMoveFailure): la inmunidad no se
#     detecta en ninguna parte del scoring; este handler es lo único que cubre
#     inmunidad Y resistencia. El umbral único (dmg==0 incluido) rellena ese hueco.
#
# LIMITACIÓN CONOCIDA (no es un bug): el fallback de switch del core está
# condicionado a @trainer.high_skill? + switch disponible. Para entrenadores por
# debajo de high_skill, hundir el score NO provoca el switch (no hay fallback que
# lo dispare), así que el spam seguirá ocurriendo. Es una limitación inherente a
# esta vía, asumida al elegirla por encima de tocar el core.
Battle::AI::Handlers::GeneralMoveScore.add(:choice_lock_movimiento_inefectivo,
  proc { |score, move, user, ai, battle|
    # Solo si el usuario está bloqueado por Choice item / Gorilla Tactics.
    # effects[PBEffects::ChoiceBand] guarda el ID del movimiento bloqueado (o nil).
    locked_move_id = user.effects[PBEffects::ChoiceBand]
    next score if !locked_move_id
    # ...y el movimiento que se puntúa ES el bloqueado.
    next score if move.id != locked_move_id
    # Solo movimientos de daño: la "inefectividad" se mide por daño estimado.
    next score unless move.damagingMove?
    # Necesitamos un rival concreto contra el que medir el daño.
    target = ai.target
    next score if !target || !target.opposes?(user)
    # Daño estimado del movimiento bloqueado contra el rival actual.
    umbral = target.totalhp * AIImprovements::CHOICE_LOCK_DANIO_MINIMO_PCT / 100.0
    next score if move.rough_damage >= umbral
    # El único movimiento usable es inefectivo. Hundir el score (sin subirlo si
    # ya estaba por debajo) para que el fallback de switch forzado del core actúe.
    next [score, Battle::AI::MOVE_USELESS_SCORE].min
  }
)

# =============================================================================
# Fix #6 — Movimientos de clima sin considerar abusadores en RESERVA
# =============================================================================

module AIImprovements
  # El core (get_score_for_weather, 006_AI_ChooseMove_GenericEffects.rb:589) ya
  # puntúa muy bien el clima MIRANDO LOS POKÉMON ACTIVOS en el campo (itera con
  # each_battler, que solo recorre @battlers vivos en pista). También cubre ya el
  # caso de "clima redundante ya activo" vía MoveFailureCheck y vía la resta de
  # get_score_for_weather(clima_actual) cuando el trainer es high_skill?.
  #
  # HUECO QUE CIERRA ESTE HANDLER: el core NO mira las RESERVAS del equipo. Si la
  # IA tiene un abusador del clima en el banquillo (p.ej. un Swift Swim que aún no
  # ha salido), poner el clima de forma proactiva no recibe ningún incentivo. Este
  # handler añade ese bonus por cada reserva viva con habilidad abusadora del clima
  # que se va a poner. No duplica al core: los Pokémon activos ya los puntúa él.

  # Function code del movimiento de clima -> símbolo de clima que coloca.
  # Nombres confirmados en 022_AI MoveEffects/001_AI_MoveEffects_Misc.rb (no hay
  # climas custom en este proyecto). ShadowSky se omite a propósito: es clima de
  # Pokémon Oscuro, sin habilidades abusadoras de equipo que incentiven ponerlo.
  CLIMA_FUNCTION_A_WEATHER = {
    "StartSunWeather"       => :Sun,
    "StartRainWeather"      => :Rain,
    "StartSandstormWeather" => :Sandstorm,
    "StartHailWeather"      => :Hail,
    "StartSnowstormWeather" => :Snowstorm
  }.freeze

  # Habilidades que se benefician de cada clima. Base = misma lista que usa el core
  # para los activos (006:667-673), confirmadas todas en PBS/abilities.txt.
  # AÑADIDOS Gen 9 confirmados en el PBS de este proyecto y que el core omite:
  #   - PROTOSYNTHESIS (abilities.txt:1147): boostea su mejor stat bajo sol.
  #   - ORICHALCUMPULSE (abilities.txt:1143): boost de Ataque bajo sol. (Nota: se
  #     auto-pone sol al entrar, así que ponérselo a mano es algo redundante para
  #     ESE Pokémon; se incluye igual porque sigue siendo un abusador del clima.)
  CLIMA_ABUSADOR_ABILITIES = {
    :Sun       => [:CHLOROPHYLL, :FLOWERGIFT, :FORECAST, :HARVEST, :LEAFGUARD,
                   :SOLARPOWER, :PROTOSYNTHESIS, :ORICHALCUMPULSE],
    :Rain      => [:DRYSKIN, :FORECAST, :HYDRATION, :RAINDISH, :SWIFTSWIM],
    :Sandstorm => [:SANDFORCE, :SANDRUSH, :SANDVEIL],
    :Hail      => [:FORECAST, :ICEBODY, :SLUSHRUSH, :SNOWCLOAK, :ICEFACE],
    :Snowstorm => [:FORECAST, :ICEBODY, :SLUSHRUSH, :SNOWCLOAK, :ICEFACE]
  }.freeze

  # Bonus por cada reserva viva con habilidad abusadora del clima a poner.
  # +4 (por debajo del +5 que el core da a un aliado ACTIVO en 006:676) porque la
  # reserva es un beneficio condicionado a que el Pokémon llegue a entrar.
  CLIMA_BONUS_POR_ABUSADOR = 4
  # Tope del bonus acumulado. Escala: un move de clima parte de MOVE_BASE_SCORE
  # (100) y get_score_for_weather suma ±5/±10; +10 le permite competir contra un
  # movimiento de daño directo sin desbordar la puntuación.
  CLIMA_BONUS_MAXIMO_RESERVAS = 10
end

# =============================================================================
# Handler H: incentivar poner clima si hay abusadores en reserva
# =============================================================================
# ALCANCE: complementa al core, no lo sustituye. Solo añade el factor "reservas",
# que el core no contempla. Registrado en GeneralMoveScore (el clima no tiene
# target, igual que B/E/G) y exige medium_skill? (mismo umbral que el core usa
# para valorar abusadores de clima en 006:666).
#
# Cierra además el hueco de clima redundante para trainers con ScoreMoves pero sin
# PredictMoveFailure (mismo patrón que Handlers A y B): si el clima objetivo ya
# está activo, no suma nada (el movimiento no debería usarse de todas formas).
Battle::AI::Handlers::GeneralMoveScore.add(:clima_con_abusador_en_reservas,
  proc { |score, move, user, ai, battle|
    weather = AIImprovements::CLIMA_FUNCTION_A_WEATHER[move.function_code]
    next score if !weather
    next score unless ai.trainer.medium_skill?
    # Si una habilidad global anula el clima, ponerlo no aporta nada.
    next score if battle.pbCheckGlobalAbility(:AIRLOCK) ||
                  battle.pbCheckGlobalAbility(:CLOUDNINE)
    # Guard de clima redundante: misma condición que el MoveFailureCheck del core
    # (001_AI_MoveEffects_Misc.rb:186). Si el clima objetivo ya está activo, o hay
    # un clima primario/forzado que no se puede sobrescribir, no sumar bonus.
    next score if [:HarshSun, :HeavyRain, :StrongWinds,
                   move.move.weatherType].include?(battle.field.weather)

    abusadores = AIImprovements::CLIMA_ABUSADOR_ABILITIES[weather]
    next score if !abusadores || abusadores.empty?

    # Índices de los Pokémon del propio lado que ya están en pista (los puntúa el
    # core); los excluimos para contar solo reservas y no duplicar.
    en_pista = battle.allSameSideBattlers(user.idxOwnSide, true).map { |b| b.pokemonIndex }
    reservas_abusadoras = 0
    battle.pbParty(user.idxOwnSide).each_with_index do |pkmn, i|
      next if !pkmn || !pkmn.able? || en_pista.include?(i)
      # Utility Umbrella anula las habilidades de lluvia/sol; no cuenta como abusador.
      next if [:Sun, :Rain].include?(weather) && pkmn.hasItem?(:UTILITYUMBRELLA)
      reservas_abusadoras += 1 if abusadores.include?(pkmn.ability_id)
    end
    next score if reservas_abusadoras == 0

    bonus = [reservas_abusadoras * AIImprovements::CLIMA_BONUS_POR_ABUSADOR,
             AIImprovements::CLIMA_BONUS_MAXIMO_RESERVAS].min
    score += bonus
    next score
  }
)

# =============================================================================
# Fix #7 — Información sobre el rival para anticipar switches (pivotes)
# =============================================================================
# La IA conoce el moveset completo del Pokémon activo rival desde el turno 1
# (AIBattler#moves -> battler.moves, sin fog-of-war), así que podemos detectar
# de forma trivial si el rival puede "pivotar" (retirarse él mismo con U-turn,
# Volt Switch, Teleport, Baton Pass, Parting Shot, Chilly Reception, Shed Tail).
#
# Dos consecuencias OPUESTAS según la categoría del movimiento de la IA:
#   - STATUS de larga duración: si el rival va a pivotar, el estado se va con él
#     y se desperdicia el turno -> PENALIZAR (Handler I).
#   - HAZARDS de entrada: castigan cada entrada nueva del rival, así que un rival
#     que pivota los hace MÁS valiosos -> BONIFICAR (Handler J).
#
# Se descartó la variante "solo si ya usó el pivote este combate" (movesUsed
# existe, pero sería incoherente: el resto del core ya conoce el moveset entero).

module AIImprovements
  # Movimientos donde el USER (el rival activo) se retira él mismo. Se EXCLUYEN
  # a propósito los SwitchOutTarget* (Dragon Tail, Circle Throw, Roar, Whirlwind):
  # esos fuerzan a salir al Pokémon de la IA, no son un pivote del rival.
  # Function codes confirmados en PBS/moves.txt.
  PIVOT_FUNCTION_CODES = %w[
    SwitchOutUserDamagingMove
    SwitchOutUserStatusMove
    SwitchOutUserPassOnEffects
    LowerTargetAtkSpAtk1SwitchOutUser
    StartSnowstormWeatherSwitchOutUser
    UserMakeSubstituteSwitchOut
  ].freeze

  # Function codes de hazards de entrada (mismos que gestiona el Handler B inline).
  HAZARD_FUNCTION_CODES = %w[
    AddSpikesToFoeSide
    AddToxicSpikesToFoeSide
    AddStealthRocksToFoeSide
    AddStickyWebToFoeSide
  ].freeze

  PIVOT_STATUS_PENALIZACION = 7   # status de larga duración vs rival que puede pivotar
  PIVOT_HAZARD_BONUS        = 6   # hazard vs rival que puede pivotar
end

# =============================================================================
# Handler I: penalizar status si el activo rival puede pivotar
# =============================================================================
# Mismo registro que Handler A (necesita `target`). Gated en medium_skill? porque
# anticipar switches es comportamiento "listo" (mismo umbral que Handlers F/H y que
# el flag ConsiderSwitching del core).
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:status_vs_pivote_rival,
  proc { |score, move, user, target, ai, battle|
    next score unless ai.trainer.medium_skill?
    next score unless move.statusMove?
    next score unless AIImprovements::STATUS_INFLICTING_CODES.include?(move.function_code)
    # Si el objetivo ya tiene estado, Handler A ya lo hunde — no apilar.
    next score if target.status != :NONE
    # Guard anti-apilamiento: si otro handler (C en HP crítico -> 60, o A/D) ya dejó
    # el score en/por debajo del suelo de inutilidad, no restar más. Garantiza que
    # Handler I solo deprioriza movimientos aún viables y nunca hunde por debajo de
    # MOVE_USELESS_SCORE de forma artificial.
    next score if score <= Battle::AI::MOVE_USELESS_SCORE
    # Excepción: si el user no tiene ningún movimiento de daño, el status puede ser
    # su única opción viable — no penalizar (mismo patrón que Handler C).
    tiene_danio = false
    user.battler.eachMoveWithIndex { |m, _i| tiene_danio = true if m.damagingMove? }
    next score unless tiene_danio
    # Si el activo rival conoce un movimiento de pivote, puede retirarse y dejar el
    # estado sin efecto — penalizar moderadamente.
    if target.battler.moves.any? { |m| AIImprovements::PIVOT_FUNCTION_CODES.include?(m.function_code) }
      score -= AIImprovements::PIVOT_STATUS_PENALIZACION
    end
    next score
  }
)

# =============================================================================
# Handler J: bonificar hazards si el activo rival puede pivotar
# =============================================================================
# Mismo registro que Handler B (los hazards no tienen `target` individual en el
# pipeline). El bonus se aplica como máximo una vez aunque haya dos rivales activos
# con pivote (dobles): se evalúa con `any?` y el `score +=` queda fuera de todo loop.
# No hace falta comprobar capa máxima: si el hazard ya está al máximo, Handler B lo
# hunde a USELESS y el bonus es irrelevante.
Battle::AI::Handlers::GeneralMoveScore.add(:hazards_vs_pivote_rival,
  proc { |score, move, user, ai, battle|
    next score unless ai.trainer.medium_skill?
    next score unless AIImprovements::HAZARD_FUNCTION_CODES.include?(move.function_code)
    foe_has_pivot = battle.allOtherSideBattlers(user.index).any? do |b|
      b.moves.any? { |m| AIImprovements::PIVOT_FUNCTION_CODES.include?(m.function_code) }
    end
    score += AIImprovements::PIVOT_HAZARD_BONUS if foe_has_pivot
    next score
  }
)

# =============================================================================
# Fix #8 — Scoring de movimientos consciente de la mega registrada (MEGASOL/DRAGONIZE)
# =============================================================================
# La decisión de mega-evolucionar (pbRegisterMegaEvolution, 001_Battle_AI.rb:66)
# solo PONE UNA BANDERA; la transformación real (pbMegaEvolve, que cambia tipos,
# stats y habilidad) no ocurre hasta la fase de ataque (010_Battle_AttackPhase.rb:38),
# DESPUÉS de que pbGetMoveScores (001_Battle_AI.rb:67) ya puntuó los movimientos.
# Por eso, durante el scoring, el battler sigue en forma BASE y la IA no ve el
# tipo/stats/habilidad que la mega le va a conceder.
#
# DECISIÓN DE DISEÑO: NO simulamos la transformación (mutar un Pokemon real a mitad
# de turno es arriesgado). En su lugar, dos handlers aplican heurísticas directas
# sobre lo que cada mega aporta, activados solo cuando la mega de este turno ya está
# registrada (la bandera ya está puesta cuando corren los handlers de scoring).
module AIImprovements
  # Especie base -> habilidad que GANA al megaevolucionar. Solo megas cuyo efecto
  # el scoring no puede ver pre-transformación. Para añadir una tercera mega basta
  # con una entrada nueva aquí (y un handler para su tipo de efecto si es distinto).
  MEGA_HABILIDAD_POR_ESPECIE = {
    :FERALIGATR => :DRAGONIZE,   # Mega Feraligatr (FERALIGITE): WATER/DRAGON
    :MEGANIUM   => :MEGASOL      # Mega Meganium (MEGANIUMITE): GRASS/FAIRY
  }.freeze

  # Devuelve la habilidad-mega que el user va a ganar ESTE turno, o nil.
  # No hace falta comprobar el Mega Stone: pbCanMegaEvolve? ya validó stone + anillo
  # antes de registrar la mega.
  def self.mega_registrada_habilidad(user, battle)
    return nil if user.battler.mega?                                  # ya transformado
    return nil unless battle.pbRegisteredMegaEvolution?(user.index)   # bandera puesta
    MEGA_HABILIDAD_POR_ESPECIE[user.battler.species]
  end

  # --- Constantes de bonus (ajustables, escala del plugin: MOVE_BASE_SCORE = 100) ---
  DRAGONIZE_BONUS_BASE = 12   # base por convertir Normal->Dragon (+20% +STAB Dragón +Atk);
                              #   escalado por efectividad de Dragón vs target
  MEGASOL_FUEGO_BONUS  = 10   # mov. Fuego con sol permanente (×1.5 al daño)
  MEGASOL_SOLAR_BONUS  = 12   # Solar Beam/Blade sin turno de carga (ganancia de tempo)
end

# =============================================================================
# Handler K: Dragonize para Mega Feraligatr
# =============================================================================
# Usa GeneralMoveAgainstTargetScore porque necesita `target` para medir la
# efectividad del NUEVO tipo (Dragón) contra el rival. El bonus se escala con esa
# efectividad usando effectiveness_of_type_against_battler (010_AIBattler.rb:237),
# que es SOLO LECTURA — no mutamos nada. No recomputamos daño exacto porque
# move.rough_damage lee stats/habilidad del battler en vivo (pre-mega: Atk 105, sin
# DRAGONIZE), así que el daño completo exigiría simular la transformación.
#
# move.type devuelve el tipo CRUDO del movimiento (011_AIMove.rb:30): pre-mega
# DRAGONIZE no está activa, así que un mov. que se "dragonizará" aún figura como
# :NORMAL. Esto rescata el caso clave: rival Fantasma (inmune a Normal, el core
# puntúa el mov. como inútil) pero neutral a Dragón.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:mega_dragonize_bonus,
  proc { |score, move, user, target, ai, battle|
    next score unless AIImprovements.mega_registrada_habilidad(user, battle) == :DRAGONIZE
    next score unless move.damagingMove? && move.type == :NORMAL
    # Efectividad del tipo Dragón contra el rival (producto de multiplicadores).
    eff = target.effectiveness_of_type_against_battler(:DRAGON)
    # Inmune a Dragón (p.ej. Hada): tras la mega seguiría sin afectar — no bonificar.
    next score if eff == 0
    # Escala: neutral (eff 1.0) -> +12; resiste ×0.5 -> +6; súper-efectivo ×2.0 -> +24.
    # La división por NORMAL_EFFECTIVE_MULTIPLIER (= 1.0) explicita la normalización.
    score + (AIImprovements::DRAGONIZE_BONUS_BASE * eff /
             Effectiveness::NORMAL_EFFECTIVE_MULTIPLIER).round
  }
)

# =============================================================================
# Handler L: Megasol para Mega Meganium
# =============================================================================
# Usa GeneralMoveScore: los efectos de MEGASOL (sol permanente) no dependen del
# target. El cálculo de daño de la IA no ve el sol porque has_active_ability?(:MEGASOL)
# es false pre-mega (011_AIMove.rb:383), de ahí el bonus explícito.
#
# FUERA DE ALCANCE (deliberado): el STAB Fairy que Mega Meganium también gana es un
# beneficio del nuevo TIPO, no de MEGASOL; queda como posible extensión futura.
Battle::AI::Handlers::GeneralMoveScore.add(:mega_megasol_bonus,
  proc { |score, move, user, ai, battle|
    next score unless AIImprovements.mega_registrada_habilidad(user, battle) == :MEGASOL
    next score unless move.damagingMove?
    # Movimiento de Fuego: tras la mega el sol da ×1.5 al daño.
    score += AIImprovements::MEGASOL_FUEGO_BONUS if move.type == :FIRE
    # Solar Beam / Solar Blade: tras la mega se ejecutan en un solo turno (sin cargar).
    score += AIImprovements::MEGASOL_SOLAR_BONUS if move.function_code == "TwoTurnAttackOneTurnInSun"
    next score
  }
)

# =============================================================================
# Fix #9 — Handler M: Drenadoras (Leech Seed) redundante
# =============================================================================
# Mirror exacto del Handler A, aplicado a Drenadoras. El core tiene un
# MoveFailureAgainstTargetCheck para "StartLeechSeedTarget"
# (022_AI MoveEffects/006_AI_MoveEffects_Healing.rb:416, devuelve true si el objetivo
# ya está sembrado), pero ese chequeo SOLO corre con PredictMoveFailure. Para
# entrenadores con ScoreMoves pero SIN PredictMoveFailure —el mismo hueco que cierran
# los Handlers A (status) y B (hazards)— la IA repite Drenadoras sobre un objetivo que
# ya las tiene, desperdiciando el turno. Este handler cierra ese hueco con el mismo
# patrón: si el target ya tiene Drenadoras, el movimiento no puede re-aplicarse y es
# inútil. Detectado durante la verificación de A–L (ver FIX9_CANDIDATOS.md).
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:leech_seed_redundante,
  proc { |score, move, user, target, ai, battle|
    next score unless move.function_code == "StartLeechSeedTarget"
    # effects[PBEffects::LeechSeed] guarda el idxOwnSide del sembrador (>= 0) o -1 si
    # no hay Drenadoras. >= 0 ⇒ ya sembrado ⇒ no puede volver a aplicarse.
    next Battle::AI::MOVE_USELESS_SCORE if target.effects[PBEffects::LeechSeed] >= 0
    next score
  }
)

# =============================================================================
# Fix #10 — Candidatos portados del Advanced AI System (Nivel 1)
# =============================================================================
# Candidatos de diseño extraídos del plugin de terceros "Advanced AI System"
# (referencias de lógica y números, NO código literal), adaptados a las APIs
# reales de nuestro core y al estilo de los Handlers A–M. Quedan 5 handlers
# (O, P, Q, R, T) que cubren huecos que el core no contempla: priorizar Destiny
# Bond proactivo, riesgo de Sucker Punch, represalia por contacto y statusear a
# rivales que se benefician del estado (Guts/Marvel Scale/Quick Feet/Poison Heal).
#
# DESCARTADO — Candidato 1 / ex-Handler N (Destiny Bond contra el rival): se
# eliminó tras verificarlo en partida porque (a) el core YA lo cubre con
# :knocking_out_a_destiny_bonder_or_grudger (007_AI_ChooseMove_OtherScores.rb) y
# ambos se apilaban, y (b) su penalización estaba invertida — penalizaba MÁS el
# trade cuanto más bajo de HP estaba el atacante, que es justo cuando más
# compensa sacrificarlo. Lo que aportaba sobre el core (caso "la IA va segunda",
# umbral KO >=1.0x vs >1.1x) no justificaba mantener lógica invertida.
#
# DESCARTADO — parte Facade del Candidato 5 / ex-Handler S: el +30 por la
# duplicación de poder de Facade era doble conteo; el core ya la aplica en
# rough_damage vía el MoveBasePower de DoublePowerIfUserPoisonedBurnedParalyzed
# (022_AI MoveEffects). La premisa errónea vino de auditar solo 021_AI.
#
# (O y P quedaron además RECORTADOS tras verificación: O ignora el bonus si la IA
# puede ganar atacando; P ya no mira el HP del rival, que el core pondera aparte.)
#
# Los candidatos conservan la numeración de FIX9_CANDIDATOS.md (de ahí el salto
# del 1); ahí están la confirmación de APIs y las decisiones de diseño.

# -----------------------------------------------------------------------------
# Candidato 2 — Destiny Bond proactivo (nuestro Pokémon)
# -----------------------------------------------------------------------------
module AIImprovements
  # Bonus por usar Destiny Bond cuando estamos a punto de morir, escalado por HP y
  # por el ORDEN DE TURNO. Destiny Bond exige USARLO y DESPUÉS ser noqueado mientras
  # sigue activo: si vamos PRIMEROS (más rápidos) lo activamos antes de morir y el KO
  # del rival lo dispara → conecta; si vamos ÚLTIMOS (más lentos) y estamos a punto de
  # morir, lo normal es que el rival nos noquee ANTES de que lleguemos a usarlo → se
  # desperdicia. (Signo corregido: antes premiaba ir lento, ver PENDIENTES.md #3.)
  DB_PROACTIVO_CRITICO          = 60  # usuario a <=25% HP
  DB_PROACTIVO_RAPIDO_BONUS     = 20  # extra si nos movemos ANTES (activamos DB y luego morimos → conecta)
  DB_PROACTIVO_LENTO_PEN        = 10  # resta si nos movemos DESPUÉS (riesgo de morir antes de usarlo)
  DB_PROACTIVO_BAJO             = 30  # usuario a <=40% HP
  DB_PROACTIVO_SANO_PEN         = 40  # demasiado sanos para sacrificarse
  DB_PROACTIVO_RIVAL_BOOSTEADO  = 15  # rival con +3 stages acumulados = objetivo de alto valor

  # Devuelve el ajuste (puede ser negativo) para Destiny Bond proactivo.
  def self.destiny_bond_proactivo_bonus(user, rival)
    hp_pct = user.hp.to_f / user.totalhp
    moves_first = user.faster_than?(rival)   # faster_than? ya respeta Trick Room
    bonus = 0
    if hp_pct <= 0.25
      bonus += DB_PROACTIVO_CRITICO
      bonus += moves_first ? DB_PROACTIVO_RAPIDO_BONUS : -DB_PROACTIVO_LENTO_PEN
    elsif hp_pct <= 0.40
      bonus += DB_PROACTIVO_BAJO
    else
      bonus -= DB_PROACTIVO_SANO_PEN
    end
    bonus += DB_PROACTIVO_RIVAL_BOOSTEADO if rival.stages.values.sum >= 3
    bonus
  end

  # ¿Tiene el usuario algún movimiento de daño USABLE que mataría al rival? Si es
  # así, la IA puede ganar atacando y no debería sacrificarse con Destiny Bond.
  # rough_damage está acoplado a @ai.target (no hay variante con target explícito),
  # y en un GeneralMoveScore (Destiny Bond es num_targets==0, 005_AI_ChooseMove.rb:51)
  # @ai.target NO está montado. Lo fijamos al rival temporalmente y lo restauramos
  # con ensure (junto a moldBreaker, que AIMove#set_up toca con ||=). Usamos AIMoves
  # independientes para no mutar @ai.@move. rival ya es un AIBattler de @battlers.
  def self.usuario_puede_matar_al_rival?(ai, user, rival)
    orig_target = ai.target
    orig_mold   = ai.battle.moldBreaker
    begin
      ai.instance_variable_set(:@target, rival)
      user.battler.moves.any? do |m|
        next false if m.nil? || m.pp == 0 || !m.damagingMove?
        aim = Battle::AI::AIMove.new(ai)
        aim.set_up(m)
        aim.rough_damage >= rival.hp
      end
    ensure
      ai.instance_variable_set(:@target, orig_target)
      ai.battle.moldBreaker = orig_mold
    end
  end
end

# =============================================================================
# Handler O: priorizar Destiny Bond cuando vamos a morir (juego proactivo)
# =============================================================================
# Destiny Bond apunta al USUARIO → se puntúa por la rama sin target, igual que
# Handler F. El rival se obtiene con each_foe_battler (en singles, el único
# activo). Gated en medium_skill? (anticipar el trade es comportamiento "listo",
# mismo umbral que I/J) + HPAware (umbrales de % de HP).
#
# Guard: si la IA ya tiene un golpe que mataría al rival, prefiere GANAR atacando
# (1-por-0) antes que sacrificarse con el trade (1-por-1), así que no se aplica el
# bonus. El ajuste por velocidad va dentro de destiny_bond_proactivo_bonus
# (ir primero suma, ir último resta — ver su comentario y PENDIENTES.md #3).
Battle::AI::Handlers::GeneralMoveScore.add(:destiny_bond_proactivo,
  proc { |score, move, user, ai, battle|
    next score unless ai.trainer.medium_skill?
    next score unless ai.trainer.has_skill_flag?("HPAware")
    next score unless move.id == :DESTINYBOND
    rival = nil
    ai.each_foe_battler(user.idxOwnSide) { |b, _i| rival ||= b }
    next score if rival.nil?
    next score if AIImprovements.usuario_puede_matar_al_rival?(ai, user, rival)
    next score + AIImprovements.destiny_bond_proactivo_bonus(user, rival)
  }
)

# -----------------------------------------------------------------------------
# Candidato 3 — Sucker Punch Risk
# -----------------------------------------------------------------------------
module AIImprovements
  # Sucker Punch falla si el rival no usa un movimiento de ataque. Un moveset con
  # mucho status → más probable que falle → penalizar. Rival con Protect (prioridad
  # alta) → riesgo extra de bloqueo aunque ataque. NO se mira el HP del rival: el
  # core ya lo pondera en su handler FailsIfTargetActed (y en sentido opuesto), así
  # que aquí solo se evalúa lo que el core no ve (ratio de status y Protect).
  SUCKER_RATIO_ALTO_PEN  = 40  # >=50% del moveset es status
  SUCKER_RATIO_MEDIO_PEN = 20  # >=25% del moveset es status
  SUCKER_PROTECT_PEN     = 15  # rival conoce algún Protect personal

  # Function codes de auto-Protect que hacen que el rival NO use un movimiento de
  # ataque ese turno (o lo bloquee con prioridad). Excluye los ProtectUserSide*
  # (Wide/Quick Guard, etc.), que no impiden que el rival ataque, y Endure.
  PROTECT_FUNCTION_CODES = [
    "ProtectUser",
    "ProtectUserBanefulBunker",
    "ProtectUserFromDamagingMovesBurningBulwark",
    "ProtectUserFromDamagingMovesKingsShield",
    "ProtectUserFromDamagingMovesObstruct",
    "ProtectUserFromDamagingMovesSilkTrap",
    "ProtectUserFromTargetingMovesSpikyShield"
  ].freeze

  # Ajuste basado SOLO en el moveset conocido del rival (sin datos de HP).
  def self.sucker_punch_delta(target)
    moves = target.battler.moves
    total = moves.length
    return 0 if total == 0
    status_ratio = moves.count(&:statusMove?).to_f / total
    delta = 0
    if status_ratio >= 0.5
      delta -= SUCKER_RATIO_ALTO_PEN
    elsif status_ratio >= 0.25
      delta -= SUCKER_RATIO_MEDIO_PEN
    end
    delta -= SUCKER_PROTECT_PEN if moves.any? { |m| PROTECT_FUNCTION_CODES.include?(m.function_code) }
    delta
  end
end

# =============================================================================
# Handler P: deprioritizar Sucker Punch si es probable que falle
# =============================================================================
# Gated en medium_skill? (lee el moveset rival, igual que Handler I). Solo evalúa
# lo que el core NO contempla en su handler FailsIfTargetActed: el RATIO de status
# del moveset rival (el core solo mira si tiene algún ataque) y si el rival lleva
# Protect. El HP del rival lo deja al core a propósito (este lo penaliza en sentido
# contrario, así que mirarlo aquí solo añadiría ruido). Caso típico (>=50% status):
# -40, cautela fuerte; ratio 0.25-0.5: -20.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:sucker_punch_riesgo,
  proc { |score, move, user, target, ai, battle|
    next score unless ai.trainer.medium_skill?
    next score unless move.id == :SUCKERPUNCH
    next score + AIImprovements.sucker_punch_delta(target)
  }
)

# -----------------------------------------------------------------------------
# Candidato 4 — Contact Punishment
# -----------------------------------------------------------------------------
module AIImprovements
  # Penalización por golpear con contacto a habilidades de represalia. El recoil
  # de Rough Skin/Iron Barbs (1/8 del HP máx) se mide como % del HP ACTUAL del
  # usuario (su propio HP, que la IA siempre conoce → no requiere HPAware).
  CONTACT_RECOIL_LETAL = 80  # el recoil nos mataría o casi (>=100% del HP actual)
  CONTACT_RECOIL_ALTO  = 40  # >=50% del HP actual
  CONTACT_RECOIL_MEDIO = 20  # >=25% del HP actual
  CONTACT_RECOIL_BAJO  = 10  # recoil menor

  CONTACT_FLAMEBODY_FISICO = 25  # Flame Body: quemar a un atacante físico duele mucho
  CONTACT_FLAMEBODY_OTRO   = 10  # Flame Body vs atacante especial: solo molesta
  CONTACT_STATIC_RAPIDO    = 20  # Static: paralizar a un atacante rápido le cuesta tempo
  CONTACT_STATIC_LENTO     = 8   # Static vs atacante lento: impacto menor
  CONTACT_POISONPOINT      = 10  # Poison Point: envenenamiento residual
  CONTACT_GOOEY            = 10  # Gooey / Tangling Hair: bajan nuestra velocidad por contacto
  CONTACT_CUTECHARM        = 20  # Cute Charm: 30% de infatuar (50%/turno de perder el turno)
  CONTACT_EFFECTSPORE      = 15  # Effect Spore: 30% de sueño/veneno/parálisis (valor esperado)

  # Penalización total por contacto contra las habilidades del target. Respeta
  # Mold Breaker (ignora las habilidades del rival).
  def self.contact_punishment_penalty(user, target, move)
    return 0 if user.has_mold_breaker?
    penalty = 0
    penalty += contact_recoil_penalty(user) if target.has_active_ability?([:ROUGHSKIN, :IRONBARBS])
    penalty += contact_status_ability_penalty(user, target, move) if user.status == :NONE
    penalty += CONTACT_GOOEY if target.has_active_ability?([:GOOEY, :TANGLINGHAIR])
    # Cute Charm: infatuación al hacer contacto. pbCanAttract? (core) resuelve género
    # (sin género incluido), ya-enamorado y Aroma Veil/Oblivious con Mold Breaker. NO
    # va bajo el guard user.status: la infatuación no es un status mayor.
    if target.has_active_ability?(:CUTECHARM) && user.battler.pbCanAttract?(target.battler, false)
      penalty += CONTACT_CUTECHARM
    end
    # Effect Spore: 30% de sueño/veneno/parálisis al hacer contacto.
    penalty += contact_effect_spore_penalty(user, target) if target.has_active_ability?(:EFFECTSPORE)
    penalty
  end

  # Effect Spore escalado por nº de estados aún aplicables al usuario (valor esperado
  # real del 30%/1-de-3). affectedByPowder? cubre Grass/Overcoat/Safety Goggles;
  # pbCan{Sleep,Poison,Paralyze}? cubren inmunidades de tipo/habilidad y el "ya tiene
  # un status mayor" (uno a la vez → con CUALQUIER status los tres dan false →
  # aplicables 0 → sin penalización). NO va bajo el guard user.status por eso mismo.
  def self.contact_effect_spore_penalty(user, target)
    return 0 unless user.battler.affectedByPowder?
    aplicables = [user.battler.pbCanSleep?(target.battler, false),
                  user.battler.pbCanPoison?(target.battler, false),
                  user.battler.pbCanParalyze?(target.battler, false)].count(true)
    return 0 if aplicables == 0
    CONTACT_EFFECTSPORE * aplicables / 3
  end

  # Habilidades que infligen estado por contacto. Solo aplican si el usuario aún no
  # tiene estado (user.status == :NONE), validado por el llamador.
  def self.contact_status_ability_penalty(user, target, move)
    penalty = 0
    penalty += move.physicalMove? ? CONTACT_FLAMEBODY_FISICO : CONTACT_FLAMEBODY_OTRO if target.has_active_ability?(:FLAMEBODY)
    penalty += user.faster_than?(target) ? CONTACT_STATIC_RAPIDO : CONTACT_STATIC_LENTO if target.has_active_ability?(:STATIC)
    penalty += CONTACT_POISONPOINT if target.has_active_ability?(:POISONPOINT)
    penalty
  end

  # Penalización del recoil de Rough Skin/Iron Barbs como % del HP actual.
  def self.contact_recoil_penalty(user)
    recoil = user.totalhp / 8
    pct = recoil * 100.0 / [user.hp, 1].max
    return CONTACT_RECOIL_LETAL if pct >= 100
    return CONTACT_RECOIL_ALTO  if pct >= 50
    return CONTACT_RECOIL_MEDIO if pct >= 25
    CONTACT_RECOIL_BAJO
  end
end

# =============================================================================
# Handler Q: penalizar movimientos de contacto contra habilidades de represalia
# =============================================================================
# contactMove?/punchingMove? NO están en el wrapper AIMove → se acceden vía
# move.move (el Battle::Move subyacente, igual que move.move.statUp en Handler E).
# Respeta Long Reach, Protective Pads y Punching Glove (este último solo anula el
# contacto de movimientos de puño). Solo movimientos de daño: las represalias por
# contacto se disparan con el impacto que hace daño.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:contact_punishment,
  proc { |score, move, user, target, ai, battle|
    next score unless move.damagingMove?
    next score unless move.move.contactMove?
    next score if user.has_active_ability?(:LONGREACH)
    next score if user.has_active_item?(:PROTECTIVEPADS)
    next score if move.move.punchingMove? && user.has_active_item?(:PUNCHINGGLOVE)
    next score - AIImprovements.contact_punishment_penalty(user, target, move)
  }
)

# -----------------------------------------------------------------------------
# Candidato 5 — Guts/Marvel Scale/Quick Feet (la parte Facade se DESCARTÓ)
# -----------------------------------------------------------------------------
# La parte Facade de este candidato (ex-Handler S) se eliminó: el core ya dobla la
# potencia de Facade en rough_damage vía el MoveBasePower handler de
# DoublePowerIfUserPoisonedBurnedParalyzed (022_AI MoveEffects/004...:322 →
# pbBasePower), así que el bonus +30 era doble conteo. La auditoría inicial no lo
# vio porque buscó base-power handlers solo en 021_AI, no en 022_AI MoveEffects.
module AIImprovements
  # No estatusar a un rival cuya habilidad MEJORA con el estado. Los tres se
  # benefician de CUALQUIER estado mayor, así que se reutiliza STATUS_INFLICTING_CODES.
  # Scald se excluye implícitamente (no es statusMove?): es daño y su quemadura es un
  # extra, no debe penalizarse su score. Mold Breaker no aplica: Guts/Marvel Scale/
  # Quick Feet son boosts pasivos posteriores, no efectos del movimiento de status.
  GUTS_PENALIZACION       = 60  # Guts: el estado le sube el Ataque ×1.5
  MARVELSCALE_PENALIZACION = 40  # Marvel Scale: el estado le sube la Defensa ×1.5
  QUICKFEET_PENALIZACION  = 30  # Quick Feet: el estado le sube la Velocidad ×1.5
end

# =============================================================================
# Handler R: no estatusar a rivales con Guts / Marvel Scale / Quick Feet
# =============================================================================
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:guts_marvel_scale_quickfeet_penalty,
  proc { |score, move, user, target, ai, battle|
    next score unless move.statusMove?
    next score unless AIImprovements::STATUS_INFLICTING_CODES.include?(move.function_code)
    next score - AIImprovements::GUTS_PENALIZACION        if target.has_active_ability?(:GUTS)
    next score - AIImprovements::MARVELSCALE_PENALIZACION if target.has_active_ability?(:MARVELSCALE)
    next score - AIImprovements::QUICKFEET_PENALIZACION   if target.has_active_ability?(:QUICKFEET)
    next score
  }
)

# -----------------------------------------------------------------------------
# Candidato 6 — Poison Heal
# -----------------------------------------------------------------------------
module AIImprovements
  # Subconjunto de STATUS_INFLICTING_CODES que inflige VENENO. Contra un rival con
  # Poison Heal el veneno lo CURA (1/8 del HP máx por turno) en vez de dañarlo.
  # OJO: "PoisonTarget" lo usan TANTO moves de estado (Polvo Veneno) como de DAÑO con
  # efecto secundario (Bomba Lodo, EffectChance 30). Por eso el handler exige statusMove?.
  POISON_INFLICTING_CODES = [
    "PoisonTarget", "BadPoisonTarget",
    "PoisonTargetLowerTargetSpeed1",
    "PoisonTargetRemoveUserBindingAndEntryHazards"
  ].freeze

  POISON_HEAL_PENALIZACION = 60  # envenenar a Poison Heal es contraproducente
end

# =============================================================================
# Handler T: no envenenar a un rival con Poison Heal
# =============================================================================
# El guard statusMove? es imprescindible (mismo motivo que en R): el function code
# "PoisonTarget" lo comparten Polvo Veneno (estado) y Bomba Lodo (daño, veneno como
# efecto secundario del 30%). Sin el guard, T hundiría -60 movimientos de DAÑO cuyo
# valor real es el daño, no el veneno (bug detectado en verificación, ver HALLAZGOS_BUGS).
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:poison_heal_penalty,
  proc { |score, move, user, target, ai, battle|
    next score unless move.statusMove?
    next score unless AIImprovements::POISON_INFLICTING_CODES.include?(move.function_code)
    next score unless target.has_active_ability?(:POISONHEAL)
    next score - AIImprovements::POISON_HEAL_PENALIZACION
  }
)

# -----------------------------------------------------------------------------
# Candidato — Reverse Abilities (Defiant / Competitive)
# -----------------------------------------------------------------------------
module AIImprovements
  # No bajar stats a un rival con Defiant (+2 Atk al bajarle CUALQUIER stat) o
  # Competitive (+2 SpAtk). Regalar +2 en el stat ofensivo principal es muy dañino,
  # y el core NO lo contempla (solo cubre Contrary).
  #
  # Discriminación target vs. user: la decide el FUNCTION CODE, no statDown.
  # Los moves que bajan stats del RIVAL empiezan por "LowerTarget*"; los que bajan al
  # USER son "LowerUser*" (Sobrecalentamiento, A bocajarro). move.move.statDown es
  # AMBIGUO: lo poblan ambos tipos (019_Move/006 lo baja al user, 019_Move/007 al target).
  #
  # El guard statusMove? es imprescindible (mismo bug clase R/T, ver HALLAZGOS_BUGS):
  # en este PBS hay muchos moves de DAÑO con codes LowerTarget* —Fuerza Lunar (95,
  # LowerTargetSpAtk1), Triturar (80, LowerTargetDefense1), Onda Certera (120,
  # LowerTargetSpDef1), Zumbido, Carantoña, Alarido…—. Sin el guard, N hundiría -45 esos
  # ataques fuertes contra un Defiant/Competitive. Los moves de status puro (Encanto,
  # Disparo Demora, Llanto Falso, Onda Anómala, Ojitos Tiernos) son Category=Status y sí
  # pasan el guard. El único LowerTarget* que manipula HP (Esfuerzo / Endeavor,
  # LowerTargetHPToUserHP) es Category=Physical, así que statusMove? también lo excluye:
  # no quedan falsos positivos por el prefijo.
  #
  # Contrary NO se toca aquí: el core ya invierte el stat-drop contra Contrary
  # (021_AI/006_AI_ChooseMove_GenericEffects.rb:329-335).
  DEFIANT_PENALIZACION     = 45   # Defiant: +2 Atk de regalo al bajarle un stat
  COMPETITIVE_PENALIZACION = 45   # Competitive: +2 SpAtk de regalo
end

# =============================================================================
# Handler N: no bajar stats a rivales con Defiant / Competitive
# =============================================================================
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:reverse_ability_defiant_competitive,
  proc { |score, move, user, target, ai, battle|
    next score unless move.statusMove?
    next score unless move.function_code.start_with?("LowerTarget")
    next score - AIImprovements::DEFIANT_PENALIZACION     if target.has_active_ability?(:DEFIANT)
    next score - AIImprovements::COMPETITIVE_PENALIZACION if target.has_active_ability?(:COMPETITIVE)
    next score
  }
)

# -----------------------------------------------------------------------------
# Candidato — Unburden
# -----------------------------------------------------------------------------
module AIImprovements
  # No activar el Unburden de un rival (x2 Velocidad al perder su item) con movimientos
  # que le quitan, destruyen o intercambian el item. El core considera Unburden cuando lo
  # activa el PROPIO usuario (Lanzamiento, consumir baya), pero los handlers contra el item
  # del rival (RemoveTargetItem/Desarme, DestroyTargetBerryOrGem/Incinerar,
  # UserTargetSwapItems/Truco — 022_AI MoveEffects/007_AI_MoveEffects_Items.rb) solo puntúan
  # preferencia de item y NO miran el Unburden del objetivo.
  #
  # Truco (UserTargetSwapItems) intercambia, no siempre deja al rival sin item; el guard
  # item_active? cubre el caso base. Si en verificación se ve sobre-penalización de Truco,
  # se acotará a que el item entrante no compense (diferible).
  UNBURDEN_TRIGGER_CODES = %w[RemoveTargetItem DestroyTargetBerryOrGem UserTargetSwapItems].freeze
  UNBURDEN_PENALIZACION  = 55   # x2 Velocidad es devastador
end

# =============================================================================
# Handler S: no activar el Unburden del rival quitándole el item
# =============================================================================
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:unburden_no_activar_rival,
  proc { |score, move, user, target, ai, battle|
    next score unless AIImprovements::UNBURDEN_TRIGGER_CODES.include?(move.function_code)
    next score unless target.has_active_ability?(:UNBURDEN)
    next score if !target.item || !target.item_active?   # sin item activo no se dispara Unburden
    next score - AIImprovements::UNBURDEN_PENALIZACION
  }
)

# =============================================================================
# Fix #11: Bug #229 AntiConsiderSwitching
# =============================================================================
# Parche de COMPORTAMIENTO (no de scoring): corrige el issue #229 del repo oficial
# de Maruno17/pokemon-essentials, confirmado por el autor y ABIERTO — no está
# parcheado ni en el core de v21.1 ni en este proyecto (no existe plugin de
# Hotfixes). Por eso lo aplicamos aquí.
#
# EL BUG: en Battle::AI#pbChooseToSwitchOut (021_AI/002_AI_Switch.rb:24-35), el
# guard `return false if !@trainer.has_skill_flag?("ConsiderSwitching")` (L27)
# vive DENTRO de la rama `else`, así que la rama `if terrible_moves` (el switch
# forzado cuando todos los movimientos son malos) nunca lo consulta. Resultado:
# un trainer con AntiConsiderSwitching (= SIN el flag ConsiderSwitching) IGNORA
# ese flag en la rama terrible_moves y se cambia igualmente, contradiciendo su
# propia declaración de "no quiero cambiar".
#
# EL FIX: replicamos vía alias el guard que el fix de #229 sube por encima del
# bloque. Para terrible_moves == true añadimos el check antes de delegar; para
# terrible_moves == false delegamos al original (que ya comprueba el flag en L27,
# sin duplicar lógica). No tocamos el core: pbChooseToSwitchOut es un método de
# Battle::AI y el plugin se carga después, así que el alias lo cubre limpiamente.
#
# IMPACTO EN HANDLER G (choice_lock_movimiento_inefectivo): G induce el switch
# hundiendo el score a MOVE_USELESS_SCORE para que el fallback de switch forzado
# del core (005_AI_ChooseMove.rb:352-368 -> pbChooseToSwitchOut(true)) actúe.
# Tras este fix, ese fallback ya NO se dispara para trainers con
# AntiConsiderSwitching, así que Handler G deja de forzar el switch en ellos.
# Esto es el comportamiento CORRECTO: esos trainers declaran explícitamente que
# no quieren cambiar, y debe respetarse por encima de la inducción de G. G sigue
# operando con normalidad para todos los trainers que sí tienen ConsiderSwitching.
class Battle::AI
  alias_method :aii_original_pbChooseToSwitchOut, :pbChooseToSwitchOut
  def pbChooseToSwitchOut(terrible_moves = false)
    return false if terrible_moves && !@trainer.has_skill_flag?("ConsiderSwitching")
    # Ítem #4 / Mecanismo 1 del Advanced AI System: anti-ping-pong por turnCount.
    # La ruta de switch forzado (005_AI_ChooseMove.rb:354-356 -> pbChooseToSwitchOut(true)
    # cuando max_score <= MOVE_USELESS_SCORE) NO mira turnCount, así que un Pokémon que
    # acaba de entrar y solo tiene movimientos malos rebota de inmediato → loop infinito
    # entre dos mons que se wallean (el clásico Blissey ↔ Toxapex). Si lleva menos de 2
    # turnos en el campo y sigue vivo, NO se le deja salir por la rama terrible_moves:
    # que juegue al menos un turno antes de poder volver a plantearse el cambio forzado.
    # La rama voluntaria (terrible_moves == false) no se toca: sus handlers ya aplican sus
    # propios guards de turnCount donde corresponde. @user.turnCount delega en
    # battler.turnCount (AIBattler).
    return false if terrible_moves && @user.turnCount < 2 && !@user.fainted?
    aii_original_pbChooseToSwitchOut(terrible_moves)
  end
end

# =============================================================================
# Ítem #4 / Mecanismo 2 del Advanced AI System: umbral de mejora vs el activo
# =============================================================================
# COMPLEMENTO de Mec. 1 (arriba). rate_replacement_pokemon (002_AI_Switch.rb:107-154)
# puntúa al candidato en ABSOLUTO: nunca compara con el Pokémon activo. El gate del
# core (choose_best_replacement_pokemon L100-101) solo exige `reserves[0][1] >= 100`,
# así que CUALQUIER reserva que supere 100 dispara el switch aunque sea solo
# marginalmente mejor que el activo → loop entre mons parecidos.
#
# FIX: aliasamos choose_best_replacement_pokemon (método de instancia de Battle::AI,
# el plugin se carga después → alias limpio, sin tocar el core). Delegamos al original
# y, si eligió una reserva, solo la aceptamos si mejora al activo por encima de un
# umbral. La comparación NO cabe en rate_replacement_pokemon (su firma no ve al activo);
# vive aquí, donde @user es el activo.
#
# DOS PROBLEMAS RESUELTOS (ver auditoría):
#  1. Asimetría de hazards: si puntuásemos al activo con rate_replacement_pokemon tal
#     cual, le restaría daño de entry hazards que NO va a sufrir si se queda en pista
#     (ya está dentro), favoreciendo el switch de más. Solución: neutralizar
#     transitoriamente los 4 efectos de hazard del lado del activo antes de puntuarlo
#     y restaurarlos con ensure (mismo idiom save/restore que Fix #8b/#13). El candidato
#     conserva sus hazards (sí los sufrirá al entrar) → asimetría CORRECTA.
#  2. Dónde vive / a quién aplicar: hay DOS llamadores de choose_best_replacement_pokemon
#     — pbChooseToSwitchOut (switch voluntario/forzado, con activo real) y
#     pbDefaultChooseNewEnemy (reemplazo tras debilitamiento, terrible_moves=true, SIN
#     activo con quien comparar). El gate `!terrible_moves && high_skill?` replica el
#     alcance del gate <100 del core (L100) y excluye automáticamente el reemplazo tras
#     faint y el switch forzado (ya cubierto por Mec. 1).
module AIImprovements
  SWITCH_MEJORA_MINIMA = 15   # el candidato debe superar al activo por >= esto para cambiar
                              # (calibrable; ver #11, rango a probar 15-25)
end

class Battle::AI
  alias_method :aii_original_choose_best_replacement_pokemon, :choose_best_replacement_pokemon
  def choose_best_replacement_pokemon(idxBattler, terrible_moves = false)
    idx = aii_original_choose_best_replacement_pokemon(idxBattler, terrible_moves)
    return idx if idx < 0                     # el core ya decidió no cambiar
    return idx if terrible_moves              # faint-replacement / switch forzado: sin activo con quien comparar
    return idx unless @trainer.high_skill?    # mismo alcance que el gate <100 del core (L100)
    # Guard "activo condenado": si el activo va a caer igual este turno (Perish Song a 1)
    # o al final del turno (daño EOR >= su HP), NO apliques el umbral: dejar que se quede a
    # morir sería peor que cambiar a un candidato solo marginalmente mejor. Mec. 2 no lo ve
    # como urgente por sí solo porque el +20 de Perish Song de rate_replacement_pokemon
    # (002_AI_Switch.rb:152) se aplica a candidato y activo por igual y SE CANCELA en la
    # resta cand_score - active_score. Sin este guard, un activo condenado con reserva apenas
    # mejor se quedaría a morir (visto en partida: Blissey muerta por tóxico estancada).
    return idx if @user.effects[PBEffects::PerishSong] == 1 ||
                  @user.rough_end_of_round_damage >= @user.hp
    # rate_replacement_pokemon es determinista (no usa pbAIRandom) → re-puntuar el
    # candidato devuelto da el MISMO score que calculó el core (que solo nos dio el índice).
    party = @battle.pbParty(idxBattler)
    cand_score   = rate_replacement_pokemon(idxBattler, party[idx], 100)
    active_score = aii_rate_active_sin_hazards(idxBattler)
    if cand_score - active_score < AIImprovements::SWITCH_MEJORA_MINIMA
      PBDebug.log_ai("#{@user.name} no cambia: la mejora es marginal " \
                     "(candidato #{cand_score} vs activo #{active_score}, Mec. 2)")
      return -1
    end
    return idx
  end

  # Puntúa al ACTIVO con los mismos criterios que un candidato (rate_replacement_pokemon,
  # baseline 100 idéntico → resta homogénea), pero neutralizando los entry hazards de su
  # propio lado: el activo no los sufrirá si se queda en pista. Save/restore transitorio,
  # mismo patrón que moldBreaker (Fix #8b) y @user/@target (Fix #13); ensure garantiza la
  # restauración aunque rate_replacement_pokemon lance.
  # NOTA: StealthRock y StickyWeb son booleanos (true/false); Spikes y ToxicSpikes son
  # enteros (contadores). El save/restore guarda y restaura el valor literal, así que es
  # correcto en ambos casos con independencia del tipo.
  # @battle.sides[idxBattler & 1] es el mismo objeto de lado que leen tanto
  # calculate_entry_hazard_damage (SR/Spikes) como @user.pbOwnSide (Toxic Spikes/Sticky Web).
  def aii_rate_active_sin_hazards(idxBattler)
    side_effects = @battle.sides[idxBattler & 1].effects
    saved = [side_effects[PBEffects::StealthRock], side_effects[PBEffects::Spikes],
             side_effects[PBEffects::ToxicSpikes], side_effects[PBEffects::StickyWeb]]
    begin
      side_effects[PBEffects::StealthRock] = false
      side_effects[PBEffects::Spikes]      = 0
      side_effects[PBEffects::ToxicSpikes] = 0
      side_effects[PBEffects::StickyWeb]   = false
      return rate_replacement_pokemon(idxBattler, @battle.battlers[idxBattler].pokemon, 100)
    ensure
      side_effects[PBEffects::StealthRock] = saved[0]
      side_effects[PBEffects::Spikes]      = saved[1]
      side_effects[PBEffects::ToxicSpikes] = saved[2]
      side_effects[PBEffects::StickyWeb]   = saved[3]
    end
  end
end

# =============================================================================
# Fix #12b — Handler U: Fake Out (Sorpresa) solo sirve el primer turno
# =============================================================================
# Mismo patrón que los Handlers A y B: cierra el hueco de los trainers con
# ScoreMoves pero SIN PredictMoveFailure. Fake Out (FlinchTargetFailsIfNotUser-
# FirstTurn) FALLA por completo si el usuario no está en su primer turno en
# pista (no hace daño ni amedrenta — "¡Pero ha fallado!" en
# 019_Move/007_MoveEffects_BattlerOther.rb:677). Pero su scoring hereda el bonus
# de flinch de FlinchTarget (003_AI_MoveEffects_BattlerOther.rb:691-692, +8), así
# que sin PredictMoveFailure la IA lo seguiría usando con score alto en turnos
# posteriores.
#
# El core YA tiene exactamente este check, pero como MoveFailureCheck
# (003_AI_MoveEffects_BattlerOther.rb:688: `next user.turnCount > 0`), que SOLO
# corre con PredictMoveFailure. Aquí lo replicamos como GeneralMoveAgainstTarget-
# Score (Fake Out es NearOther → targets_foe → se puntúa contra el rival) para
# que también aplique sin ese flag.
#
# turnCount en el momento del scoring está PRE-incremento: vale 0 en el primer
# turno de este Pokémon en pista y >= 1 después. Por eso `> 0` = "no es su primer
# turno" = Fake Out fallará. (En la ejecución real, 019_Move usa `> 1` porque ahí
# turnCount ya está incrementado: el mismo desfase de +1, ambos consistentes.)
# user.turnCount funciona directo: AIBattler delega en battler.turnCount
# (010_AIBattler.rb:29).
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:fake_out_solo_primer_turno,
  proc { |score, move, user, target, ai, battle|
    next score unless move.function_code == "FlinchTargetFailsIfNotUserFirstTurn"
    # No es el primer turno de este Pokémon en pista → Fake Out falla por completo.
    next Battle::AI::MOVE_USELESS_SCORE if user.turnCount > 0
    next score
  }
)

module AIImprovements
  # Habilidades "snowball": dan un boost de stat al noquear a un Pokémon.
  SNOWBALL_ABILITIES = %i[
    MOXIE BEASTBOOST CHILLINGNEIGH GRIMNEIGH ASONECHILLINGNEIGH ASONEGRIMNEIGH
  ].freeze
  SNOWBALL_BONUS_KO           = 15   # rematar evita el snowball → refuerza el KO del core
  SNOWBALL_PENALIZACION_SETUP = 12   # dejarlo a HP bajo sin matar = peligroso
  SNOWBALL_HP_UMBRAL_PELIGRO  = 0.35 # fracción de HP que define "zona de peligro"
  SNOWBALL_DANIO_MINIMO       = 0.20 # daño mín. (fracción totalhp) para que cuente el setup
  SNOWBALL_BONUS_YA_BOOSTEADO = 12   # el rival ya tiene +1 en Atk/SpAtk → urge matarlo
end

# =============================================================================
# Handler V — "Snowball" (Moxie / Beast Boost / habilidades Neigh)
# =============================================================================
# PROBLEMA (PENDIENTES.md #1): los rivales con habilidades snowball ganan un boost
# de stat CADA VEZ que noquean a un Pokémon (Moxie/Beast Boost = +1 Atk/mejor stat;
# Chilling/Grim Neigh y sus As One = +1 Atk/SpAtk). Si no se las corta, hacen bola
# de nieve. El core no lo modela: trata a estos rivales como a cualquier otro.
#
# DISEÑO (tres componentes, todos dependientes de HP del rival → gated por HPAware,
# coherente con Handlers C/F/N). El bloqueo histórico ("penalizar el no-KO sin anular
# el +15 del core por KO") se resuelve REFORZANDO el KO en vez de penalizar:
#   (1) KO previsto → BONUS: rematar evita el snowball. Se SUMA al +15 del core (no
#       conflicta): contra un snowball mon, el KO vale más que un KO equivalente
#       contra un rival normal.
#   (2) NO mata pero lo deja en zona de peligro (< 35% HP) con un golpe no trivial
#       (> 20% de su HP máximo) → PENALIZACIÓN: es la situación arriesgada — el rival
#       puede noquearnos el turno siguiente y llevarse el boost gratis.
#   (3) El rival YA tiene +1 o más en Atk o SpAtk → BONUS adicional: urge cortarlo
#       antes de que siga boosteando. Acumulable con (1).
# move.rough_damage devuelve daño en PUNTOS de HP absolutos (011_AIMove.rb:136-140),
# por eso (1) compara `>= target.hp` y (2) divide entre `target.totalhp` para la
# fracción. rough_damage lee @ai.target, que es el `target` de este registro.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:snowball_ability_priority,
  proc { |score, move, user, target, ai, battle|
    next score unless ai.trainer.has_skill_flag?("HPAware")
    next score unless move.damagingMove?
    next score unless target.has_active_ability?(AIImprovements::SNOWBALL_ABILITIES)

    dmg = move.rough_damage  # daño estimado (puntos de HP) contra el target actual

    # (1) KO previsto: rematar evita que snowballee. Refuerza el +15 del core.
    score += AIImprovements::SNOWBALL_BONUS_KO if dmg >= target.hp

    # (2) No mata pero lo deja en zona de peligro con un golpe no trivial: el rival
    #     puede noquearnos el turno siguiente y obtener el boost gratis → penalizar.
    if dmg < target.hp &&
       target.hp.to_f / target.totalhp < AIImprovements::SNOWBALL_HP_UMBRAL_PELIGRO &&
       dmg.to_f / target.totalhp > AIImprovements::SNOWBALL_DANIO_MINIMO
      score -= AIImprovements::SNOWBALL_PENALIZACION_SETUP
    end

    # (3) El rival YA tiene +1 o más en Atk o SpAtk: urge matarlo. Acumulable con (1).
    if (target.stages[:ATTACK] || 0) >= 1 || (target.stages[:SPECIAL_ATTACK] || 0) >= 1
      score += AIImprovements::SNOWBALL_BONUS_YA_BOOSTEADO
    end

    next score
  }
)

# =============================================================================
# Fix #13 — Full Restore mal usado (Área 3)
# =============================================================================
# PROBLEMA: choose_item_to_use (021_AI/003_AI_UseItem.rb:115-123) decide curar
# SOLO por umbral de HP (hp <= totalhp/4, o <= totalhp/2 con 30% de azar), sin
# comprobar si el Pokémon sobrevive el turno. Así la IA malgasta Full Restore /
# Max Potion curando a un mon que el rival noquea igualmente ese mismo turno.
#
# ALCANCE: dos casos, ambos "curar es malgastar el turno porque morimos igual":
#   CASO ORIGINAL — rival MÁS RÁPIDO + KO garantizado incluso curando al máximo.
#   CASO INVERSO (Fix #13b) — somos MÁS RÁPIDOS pero curar tampoco salva: (1) somos más
#     rápidos (atacamos primero) Y (2) el rival nos noquea aunque curemos al máximo.
#     (Hubo una 3ª condición "no podemos matar al rival"; se ELIMINÓ — ver más abajo.)
#
# VÍA (sin tocar el core): alias de choose_item_to_use (método de instancia de
# Battle::AI). Se llama al original y, si devolvió un item de curación de HP del
# PROPIO activo y el KO es inevitable, se devuelve nil (la IA no usa item → ataca).
# Reutilizamos así el umbral/RNG del original en vez de reimplementarlo.
#
# CÁLCULO DEL KO: rough_damage lee @ai.user (atacante) Y @ai.target (defensor)
# (011_AIMove.rb:100-101). Para modelar al RIVAL atacándonos hay que intercambiar
# AMBOS ivars (@user := rival, @target := nuestro mon) y restaurarlos con ensure
# (el helper usuario_puede_matar_al_rival? solo cambiaba @target porque allí
# nuestro mon ya era el atacante). moldBreaker se fija al del rival (es el atacante,
# replica 005_AI_ChooseMove.rb:154). Bar conservador (>= totalhp, curación total
# asumida): solo se suprime si ni curarse al máximo salva al mon → falsos positivos
# raros (rough_damage no asume crítico en moves normales, 011_AIMove.rb:105-107).
#
# CASO INVERSO — POR QUÉ NO hay condición "no podemos matar al rival": tener un golpe
# letal NO justifica curar. choose_item_to_use elige el ítem ANTES del scoring de
# movimientos, así que ese guard no hacía que la IA atacase — solo dejaba que curase
# (malgastando el turno) aunque pudiera matar, y el rival la remataba igual (cumple (2)).
# Suprimir la cura hace que la IA ataque: si puede matar, gana; si no, no gasta el item.
# LIMITACIÓN: faster_than? no contempla prioridad del rival; rough_damage no asume tirada
# mínima → en KOs ajustados podría actuar sobre un KO no 100% garantizado (#11).
#
# EDGE CASE Guts / Quick Feet / Flare Boost / Toxic Boost + status-cure: suprimir
# la curación cuando el KO es inevitable es DOBLEMENTE correcto para un mon así
# statuseado — no malgasta el item Y conserva el boost ofensivo/defensivo que le da
# el estado (curarlo lo perdería). El fix nunca borra por error un estado
# "beneficioso" en una situación donde curar tendría sentido.
class Battle::AI
  alias_method :aii_original_choose_item_to_use, :choose_item_to_use
  def choose_item_to_use
    result = aii_original_choose_item_to_use
    return result if result.nil?
    return result unless @trainer.high_skill?   # coherente con el resto del plugin
    item = result[0]
    # Solo interceptar curación de HP del PROPIO activo (no revives a reservas, no
    # x-items). result[1] es el party_index objetivo; debe ser el del activo @user
    # (party_index confirmado en AIBattler, 010_AIBattler.rb:5).
    es_curacion_hp = (HP_HEAL_ITEMS.include?(item) || FULL_RESTORE_ITEMS.include?(item)) &&
                     result[1] == @user.party_index
    return result unless es_curacion_hp
    # Si el rival noquea igual aun curando al máximo, curar es malgastar el turno.
    if aii_rival_ko_garantizado_post_curacion?   # caso original: somos más lentos
      PBDebug.log_ai("#{@user.name} NO se cura: el rival es más rápido y lo noquea igual (Fix #13)")
      return nil
    end
    if aii_curar_inutil_siendo_mas_rapido?        # caso inverso (Fix #13b)
      PBDebug.log_ai("#{@user.name} NO se cura: es más rápido pero el rival lo noquea aun curando al máximo (Fix #13b)")
      return nil
    end
    result
  end

  # CASO ORIGINAL: ¿puede el rival noquear a @user este turno aun curando al máximo,
  # siendo el rival MÁS RÁPIDO? (el caso "somos más rápidos" lo cubre el helper inverso).
  def aii_rival_ko_garantizado_post_curacion?
    rival = nil
    each_foe_battler(@user.idxOwnSide) { |b, _i| rival ||= b }
    return false if rival.nil?
    return false if @user.faster_than?(rival)   # más rápidos → lo trata el caso inverso
    aii_rival_noquea_desde_hp_maximo?(rival)
  end

  # CASO INVERSO (Fix #13b): suprime la curación cuando se cumplen LAS TRES condiciones:
  #  (1) somos MÁS RÁPIDOS que el rival (atacamos primero), y
  #  (2) el rival nos NOQUEA aunque curemos al máximo (daño rival >= HP total).
  # ELIMINADA una 3ª condición "NO podemos matar al rival": no era razón para permitir la
  # curación. choose_item_to_use decide el ítem ANTES del scoring de movimientos, así que
  # ese guard NO hacía que la IA atacase — solo dejaba que curara (malgastando el turno)
  # aunque pudiera matar, y el rival la remataba igual por (2). Suprimir la cura hace que la
  # IA ataque: si puede matar, gana; si no, al menos no gasta el item. Por eso atacar es
  # siempre >= curar cuando (1)+(2) se cumplen, mate o no mate al rival.
  def aii_curar_inutil_siendo_mas_rapido?
    rival = nil
    each_foe_battler(@user.idxOwnSide) { |b, _i| rival ||= b }
    return false if rival.nil?
    return false unless @user.faster_than?(rival)   # (1) somos más rápidos
    aii_rival_noquea_desde_hp_maximo?(rival)        # (2) nos mata aun curando al máximo
  end

  # ¿El rival noquea a @user este turno aunque curemos al máximo? (speed-agnostic;
  # compartido por el caso original y el inverso). rough_damage usa @ai.user (atacante)
  # y @ai.target (defensor): intercambiamos @user:=rival, @target:=nuestro mon y fijamos
  # moldBreaker al del rival (es el atacante); todo se restaura con ensure.
  def aii_rival_noquea_desde_hp_maximo?(rival)
    hp_objetivo = @user.battler.totalhp          # pesimista: asume curación total
    orig_user   = @user
    orig_target = @target
    orig_mold   = @battle.moldBreaker
    begin
      instance_variable_set(:@user, rival)
      instance_variable_set(:@target, orig_user)
      @battle.moldBreaker = rival.has_mold_breaker?
      rival.battler.moves.any? do |m|
        next false if m.nil? || m.pp == 0 || !m.damagingMove?
        aim = Battle::AI::AIMove.new(self)
        aim.set_up(m)
        aim.rough_damage >= hp_objetivo
      end
    ensure
      instance_variable_set(:@user, orig_user)
      instance_variable_set(:@target, orig_target)
      @battle.moldBreaker = orig_mold
    end
  end
end

# =============================================================================
# Fix #8b — No megaevolucionar si ya gano el turno sin hacerlo
# =============================================================================
# El core decide la mega con "siempre que se pueda": pbEnemyShouldMegaEvolve?
# (021_AI/004_AI_MegaEvolve.rb:6-12) devuelve true en cuanto pbCanMegaEvolve? lo
# permite, y se llama en 001_Battle_AI.rb:66 ANTES de pbGetMoveScores. Eso gasta la
# (única) megaevolución del combate aunque no aporte nada ese turno.
#
# REGLA (acordada): si en forma BASE el usuario YA es más rápido que el rival Y tiene
# un golpe que lo noquea, megaevolucionar ahora es innecesario para asegurar el KO de
# este turno → se RESERVA la mega (solo hay una por combate; puede hacerle falta a otro
# Pokémon del equipo más adelante). En cualquier otro caso se delega al core (se mega).
#
# VÍA (sin tocar el core): alias de pbEnemyShouldMegaEvolve? (método de instancia de
# Battle::AI), como Fix #11/#13. Se delega primero al original (respeta su gate
# pbCanMegaEvolve? y su log) y solo se VETA cuando se cumple la regla. Gated en
# high_skill? (reservar la mega es juego avanzado; coherente con Fix #13; el core no
# tiene gating, así que esto es un opt-in conservador) y restringido a SINGLES (un
# único rival activo): en dobles "más rápido que el rival"/"puedo matarlo" son ambiguos.
#
# El "puedo matar al rival" se mide con usuario_puede_matar_al_rival? (el helper del
# Handler O), que estima el daño en forma BASE vía rough_damage — justo lo que queremos:
# ¿basta mi forma actual, SIN la mega, para el KO? La velocidad también se lee en base
# (user.faster_than?, ya respeta Trick Room).
#
# moldBreaker: rough_damage consulta being_mold_broken? (Unaware, inmunidades por
# habilidad) y efectividad de tipo (011_AIMove.rb:114,120,173), que dependen de
# @battle.moldBreaker. El helper lo guarda/restaura pero NO lo fija al del usuario —
# funciona cuando lo llama el Handler O porque ahí (durante el scoring) ya está montado
# para @user (005_AI_ChooseMove.rb:154), pero AQUÍ (antes del scoring) no. Por eso lo
# fijamos a @user.has_mold_breaker? y lo restauramos con ensure.
#
# LIMITACIONES (mismas que el resto del plugin): rough_damage no asume tirada mínima, así
# que en KOs muy ajustados podría reservar la mega con un KO no 100% garantizado (ver
# PENDIENTES.md #11); faster_than? no contempla un movimiento de prioridad del rival.
# Doble log: el original loguea "will Mega Evolve" y luego este alias loguea el veto
# (contradictorio a la vista pero trazable: se ve que el core quería y #8b lo vetó).
class Battle::AI
  alias_method :aii_original_pbEnemyShouldMegaEvolve?, :pbEnemyShouldMegaEvolve?
  def pbEnemyShouldMegaEvolve?
    should = aii_original_pbEnemyShouldMegaEvolve?
    return should unless should              # el core ya dijo que no
    return should unless @trainer.high_skill?
    # Solo singles: exactamente un rival activo (en dobles no intervenimos).
    foes = []
    each_foe_battler(@user.idxOwnSide) { |b, _i| foes << b }
    return should if foes.length != 1
    rival = foes[0]
    return should unless @user.faster_than?(rival)   # base ya es más rápido
    # ¿Mata al rival en forma BASE? rough_damage necesita moldBreaker de @user montado.
    orig_mold = @battle.moldBreaker
    begin
      @battle.moldBreaker = @user.has_mold_breaker?
      puede_matar = AIImprovements.usuario_puede_matar_al_rival?(self, @user, rival)
    ensure
      @battle.moldBreaker = orig_mold
    end
    if puede_matar
      PBDebug.log_ai("#{@user.name} NO megaevoluciona: ya mata al rival sin la mega y es más rápido (Fix #8b)")
      return false
    end
    should
  end
end

# =============================================================================
# Handler W: no re-aplicar un efecto de equipo/campo que ya está activo
# =============================================================================
# ALCANCE: Exclusivo para entrenadores SIN PredictMoveFailure. Mismo razonamiento
# que Handler B: cuando PredictMoveFailure está activo, pbPredictMoveFailure
# (línea 38, 005_AI_ChooseMove.rb) devuelve true vía el MoveFailureCheck del core,
# la puntuación se fija en MOVE_FAIL_SCORE y se llama a `next` — pbGetMoveScore
# nunca corre, así que este handler tampoco. Para todos los demás entrenadores el
# MoveEffectScore específico SÍ corre y suma bonus aunque el efecto ya esté puesto,
# por lo que la IA re-castea y malgasta el turno.
#
# Cada efecto replica exactamente el guard que su MoveFailureCheck del core ya hace.
# GeneralMoveScore corre para todos los movimientos y se aplica DESPUÉS del
# MoveEffectScore específico (005_AI_ChooseMove.rb:286→290), así que el
# MOVE_USELESS_SCORE se impone sobre cualquier bonus que aquéllos hayan sumado.
#
# Trick Room (StartSlowerBattlersActFirst) queda EXCLUIDO: no tiene MoveFailureCheck
# y su mecánica es un toggle (re-usarlo lo cancela), no una redundancia.
Battle::AI::Handlers::GeneralMoveScore.add(:efecto_equipo_campo_ya_activo,
  proc { |score, move, user, ai, battle|
    side = user.pbOwnSide
    case move.function_code
    when "StartUserSideDoubleSpeed"                    # Viento Afín/Tailwind (mirror de 002_AI...BattlerStats.rb:1843)
      next Battle::AI::MOVE_USELESS_SCORE if side.effects[PBEffects::Tailwind] > 0
    when "StartWeakenPhysicalDamageAgainstUserSide"   # Reflejo/Reflect (mirror de 004_AI...MoveAttributes.rb:709)
      next Battle::AI::MOVE_USELESS_SCORE if side.effects[PBEffects::Reflect] > 0
    when "StartWeakenSpecialDamageAgainstUserSide"    # Pantalla de Luz/Light Screen (mirror de 004_AI...MoveAttributes.rb:741)
      next Battle::AI::MOVE_USELESS_SCORE if side.effects[PBEffects::LightScreen] > 0
    when "StartWeakenDamageAgainstUserSideIfHail"     # Velo Aurora/Aurora Veil (mirror de 004_AI...MoveAttributes.rb:773)
      next Battle::AI::MOVE_USELESS_SCORE if side.effects[PBEffects::AuroraVeil] > 0
      # El FailureCheck original también exige granizo/nieve; replicar esa precondición.
      next Battle::AI::MOVE_USELESS_SCORE if ![:Hail, :Snowstorm].include?(user.battler.effectiveWeather)
    when "StartUserSideImmunityToInflictedStatus"     # Velo Sagrado/Safeguard (mirror de 003_AI...BattlerOther.rb:630)
      next Battle::AI::MOVE_USELESS_SCORE if side.effects[PBEffects::Safeguard] > 0
    when "StartUserSideImmunityToStatStageLowering"   # Neblina/Mist (mirror de 002_AI...BattlerStats.rb:1661)
      next Battle::AI::MOVE_USELESS_SCORE if side.effects[PBEffects::Mist] > 0
    when "UserMakeSubstitute"                          # Sustituto/Substitute (mirror de 001_AI...Misc.rb MoveFailureCheck)
      # NOTA: Sustituto NO es un efecto de lado/campo, sino un volátil del PROPIO
      # usuario (effects[], no pbOwnSide.effects[]). Se atiende aquí por compartir el
      # hook GeneralMoveScore (Target = User, sin target individual). El MoveFailureCheck
      # del core comprueba user.effects[PBEffects::Substitute] > 0, pero el MoveEffectScore
      # no lo replica, así que sin PredictMoveFailure la IA re-castea Sustituto en vano.
      next Battle::AI::MOVE_USELESS_SCORE if user.effects[PBEffects::Substitute] > 0
    end
    next score
  }
)

# =============================================================================
# Fix #9-bis — Handler X: no re-aplicar un efecto volátil de OBJETIVO ya activo
# =============================================================================
# Misma familia que A/B/M/W, pero para efectos volátiles que se aplican sobre el
# objetivo (no estado primario, no de lado/campo). El MoveFailureAgainstTargetCheck
# del core comprueba "efecto ya activo sobre el target", pero SOLO corre con
# PredictMoveFailure; el MoveEffectAgainstTargetScore específico (que siempre corre)
# NO replica ese guard, así que sin el flag la IA repite Disable/Encore/Taunt/Torment/
# Heal Block/Embargo/Maldición sobre un objetivo que ya los tiene.
#
# Cada rama replica EXACTAMENTE el guard que su MoveFailureAgainstTargetCheck del core
# ya hace (todos en 022_AI MoveEffects/, verificados uno a uno). Se registra en
# GeneralMoveAgainstTargetScore (como Handler A/M): corre tras el MoveEffectAgainstTargetScore
# específico, así que MOVE_USELESS_SCORE se impone sobre cualquier bonus previo.
#
# EXCLUIDO — Yawn (SleepTargetNextTurn): su MoveEffectAgainstTargetScore (copiado de
# SleepTarget) YA replica `next useless_score if target.effects[PBEffects::Yawn] > 0`
# de forma incondicional, así que el hueco no existe para Yawn.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:efecto_volatil_target_ya_activo,
  proc { |score, move, user, target, ai, battle|
    case move.function_code
    when "DisableTargetLastMoveUsed"                   # Anulación/Disable (mirror de 009_AI...SwitchingActing.rb:711)
      next Battle::AI::MOVE_USELESS_SCORE if target.effects[PBEffects::Disable] > 0
    when "DisableTargetUsingDifferentMove"             # Otra Vez/Encore (mirror de 009_AI...SwitchingActing.rb:763)
      next Battle::AI::MOVE_USELESS_SCORE if target.effects[PBEffects::Encore] > 0
    when "DisableTargetStatusMoves"                    # Mofa/Taunt (mirror de 009_AI...SwitchingActing.rb:815)
      next Battle::AI::MOVE_USELESS_SCORE if target.effects[PBEffects::Taunt] > 0
    when "DisableTargetUsingSameMoveConsecutively"     # Tormento/Torment (mirror de 009_AI...SwitchingActing.rb:738)
      next Battle::AI::MOVE_USELESS_SCORE if target.effects[PBEffects::Torment]
    when "DisableTargetHealingMoves"                   # Anticura/Heal Block (mirror de 009_AI...SwitchingActing.rb:870)
      next Battle::AI::MOVE_USELESS_SCORE if target.effects[PBEffects::HealBlock] > 0
    when "StartTargetCannotUseItem"                    # Embargo (mirror de 007_AI...Items.rb:173)
      next Battle::AI::MOVE_USELESS_SCORE if target.effects[PBEffects::Embargo] > 0
    when "CurseTargetOrLowerUserSpd1RaiseUserAtkDef1"  # Maldición/Curse — SOLO rama Fantasma
      # Replica EXACTO el guard de entrada del MoveEffectAgainstTargetScore del core
      # (008_AI...ChangeMoveEffect.rb:117-118): solo la rama Fantasma maldice al objetivo.
      # En la rama no-Fantasma (sube Atk/Def, baja Vel del usuario) este move no toca al
      # target, así que NO debe hundirse aquí.
      next score if !user.has_type?(:GHOST) &&
                    !(move.rough_type == :GHOST && user.has_active_ability?([:LIBERO, :PROTEAN]))
      next Battle::AI::MOVE_USELESS_SCORE if target.effects[PBEffects::Curse]
    end
    next score
  }
)

# =============================================================================
# Handler Y: no atacar a rivales que ABSORBEN/son INMUNES al tipo por habilidad
# =============================================================================
# Fix #12. Sin el skill flag PredictMoveFailure, el core NUNCA corre la detección
# de inmunidad por habilidad: pbImmunityByAbility (005_AI_ChooseMove.rb:214) solo
# se invoca desde pbGetMoveScoreAgainstTarget (:306) bajo ese flag. Y rough_damage
# solo mira efectividad de TIPO, no absorción por habilidad. Resultado: la IA
# spameaba p.ej. Hidroariete (Agua) contra Vaporeon/Water Absorb prediciendo daño
# cuando en realidad lo cura.
#
# El core tampoco lo cubre por otra vía: :trigger_target_ability_or_item_upon_hit
# (007_AI...OtherScores.rb:374) solo mira OnBeingHit/AfterMoveUseFromTarget (Static,
# Flame Body, Rough Skin...), un HandlerHash DISTINTO de MoveImmunity, y solo aplica -8.
#
# Se reutiliza el helper del core pokemon_can_absorb_move?(pkmn, move, move_type)
# (008_AI_Utilities.rb:43), que cubre todas las habilidades MoveImmunity:
# WATERABSORB/DRYSKIN/STORMDRAIN, VOLTABSORB/LIGHTNINGROD/MOTORDRIVE, FLASHFIRE/
# WELLBAKEDBODY, SAPSIPPER, EARTHEATER, BULLETPROOF, SOUNDPROOF, GOODASGOLD y
# WONDERGUARD. Ya guarda ability_active? internamente (respeta Neutralizing Gas etc.).
#
# LEVITATE (inmunidad a Tierra) NO entra aquí: no es MoveImmunity, va por
# pokemon_airborne?/efectividad de tipo, que rough_damage SÍ evalúa sin el flag.
#
# WONDER GUARD documentado: el helper devuelve !super_effective_type? (008...:72).
# Con un golpe SÍ super-efectivo devuelve false → este handler NO penaliza → correcto
# (el core deja pasar el super-efectivo). Solo hunde los golpes que Wonder Guard anula.
#
# Sin gating de skill: es comportamiento básico (aplica a cualquier nivel), igual que
# Handlers A/B/M/W/X. move.rough_type es el tipo efectivo tras Libero/-ate/etc.
Battle::AI::Handlers::GeneralMoveAgainstTargetScore.add(:target_absorbs_move_by_ability,
  proc { |score, move, user, target, ai, battle|
    next score unless move.damagingMove?
    next score if target.being_mold_broken?   # Molde Roto ignora estas inmunidades
    next score unless ai.pokemon_can_absorb_move?(target, move, move.rough_type)
    next Battle::AI::MOVE_USELESS_SCORE
  }
)

# =============================================================================
# Wrappers anti-crash: guards antes vivían en el core, ahora viven aquí
# =============================================================================
# Patrón "capturar y delegar": se guarda el proc del handler del core (registrado
# antes, porque los plugins cargan después) y se sobrescribe el mismo function_code
# con un wrapper que aplica el guard y luego delega al original. HandlerHash#add
# sobrescribe (@hash[id] = handler) y #trigger ejecuta un único handler, así que el
# wrapper reemplaza al del core sin apilarse ni replicar su aritmética. El core queda
# intacto. Ver HALLAZGOS_BUGS.md (Bug Spikes/ToxicSpikes y Bug Encore).

# --- Guard Spikes: con 3 capas [10,7,5][3] = nil → nil * length revienta ---
_orig_add_spikes = Battle::AI::Handlers::MoveEffectScore["AddSpikesToFoeSide"]
Battle::AI::Handlers::MoveEffectScore.add("AddSpikesToFoeSide",
  proc { |score, move, user, ai, battle|
    next Battle::AI::MOVE_USELESS_SCORE if user.pbOpposingSide.effects[PBEffects::Spikes] >= 3
    next _orig_add_spikes.call(score, move, user, ai, battle)
  }
)

# --- Guard Toxic Spikes: con 2 capas [8,5][2] = nil → nil * length revienta ---
_orig_add_toxic_spikes = Battle::AI::Handlers::MoveEffectScore["AddToxicSpikesToFoeSide"]
Battle::AI::Handlers::MoveEffectScore.add("AddToxicSpikesToFoeSide",
  proc { |score, move, user, ai, battle|
    next Battle::AI::MOVE_USELESS_SCORE if user.pbOpposingSide.effects[PBEffects::ToxicSpikes] >= 2
    next _orig_add_toxic_spikes.call(score, move, user, ai, battle)
  }
)

# --- Guard Encore: lastRegularMoveUsed nil (turno 1) o ID no registrado (Struggle/
# Forcejeo) → GameData::Move.get lanza "Unknown ID". Sin PredictMoveFailure el
# MoveFailureAgainstTargetCheck no corre y el crash llega a este handler. ---
_orig_disable_diff_move = Battle::AI::Handlers::MoveEffectAgainstTargetScore["DisableTargetUsingDifferentMove"]
Battle::AI::Handlers::MoveEffectAgainstTargetScore.add("DisableTargetUsingDifferentMove",
  proc { |score, move, user, target, ai, battle|
    next score if !target.battler.lastRegularMoveUsed ||
                  !GameData::Move.exists?(target.battler.lastRegularMoveUsed)
    next _orig_disable_diff_move.call(score, move, user, target, ai, battle)
  }
)
